// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "../base/FlashLoanBase.sol";
import "../libraries/DexRouter.sol";
import "../libraries/SafeMath.sol";
import "../interfaces/IERC20.sol";

contract MultiProtocolArbitrage is FlashLoanBase {
    using SafeMath for uint256;

    // Minimum profit threshold (in wei, e.g., 0.01 ETH = 10^16)
    uint256 public constant MIN_PROFIT_THRESHOLD = 10**16;

    // Maximum slippage allowed (2%)
    uint256 public constant MAX_SLIPPAGE = 200; // basis points

    // Events
    event ArbitrageExecuted(
        address indexed tokenIn,
        address indexed tokenOut,
        uint256 amountIn,
        uint256 profit,
        uint256 gasCost
    );

    event ArbitrageOpportunityFound(
        address tokenA,
        address tokenB,
        uint256 priceDiff,
        uint256 estimatedProfit
    );

    struct ArbitrageParams {
        address tokenIn;        // Token to flash loan and start with
        address tokenOut;       // Token to arbitrage against
        uint256 amountIn;       // Amount to flash loan
        bytes swapPath1;        // Path for first DEX (e.g., Uniswap)
        bytes swapPath2;        // Path for second DEX (e.g., SushiSwap)
        uint256 expectedProfit; // Expected profit after arbitrage
    }

    constructor(address _poolAddressesProvider, address _profitRecipient)
        FlashLoanBase(_poolAddressesProvider, _profitRecipient)
    {}

    /**
     * @dev Execute arbitrage between two DEXes
     * @param params Arbitrage parameters
     */
    function executeArbitrage(ArbitrageParams calldata params) external {
        require(params.amountIn > 0, "MultiProtocolArbitrage: amount must be > 0");
        require(params.expectedProfit >= MIN_PROFIT_THRESHOLD, "MultiProtocolArbitrage: profit too low");

        // Check for arbitrage opportunity
        bool opportunityExists = _checkArbitrageOpportunity(
            params.tokenIn,
            params.tokenOut,
            params.amountIn,
            params.swapPath1,
            params.swapPath2
        );

        require(opportunityExists, "MultiProtocolArbitrage: no arbitrage opportunity");

        // Encode params for flash loan callback
        bytes memory flashLoanParams = abi.encode(params);

        // Execute flash loan
        executeFlashLoan(params.tokenIn, params.amountIn, flashLoanParams);
    }

    /**
     * @dev Aave flash loan callback - executes the arbitrage logic
     */
    function executeOperation(
        address[] calldata assets,
        uint256[] calldata amounts,
        uint256[] calldata premiums,
        address initiator,
        bytes calldata params
    ) external override onlyPool returns (bool) {
        ArbitrageParams memory arbitrageParams = abi.decode(params, (ArbitrageParams));

        uint256 amountIn = amounts[0];
        uint256 premium = premiums[0];
        address tokenIn = assets[0];

        emit FlashLoanExecuted(tokenIn, amountIn, premium);

        uint256 initialGas = gasleft();

        // Step 1: Split amount between two DEX paths
        uint256 amountForDex1 = amountIn.div(2);
        uint256 amountForDex2 = amountIn.sub(amountForDex1);

        // Step 2: Execute arbitrage
        // Path 1: tokenIn -> tokenOut on DEX1, then tokenOut -> tokenIn on DEX2
        uint256 profit1 = _executeArbitragePath(
            tokenIn,
            arbitrageParams.tokenOut,
            amountForDex1,
            arbitrageParams.swapPath1,
            arbitrageParams.swapPath2
        );

        // Path 2: tokenIn -> tokenOut on DEX2, then tokenOut -> tokenIn on DEX1
        uint256 profit2 = _executeArbitragePath(
            tokenIn,
            arbitrageParams.tokenOut,
            amountForDex2,
            arbitrageParams.swapPath2,
            arbitrageParams.swapPath1
        );

        uint256 totalProfit = profit1.add(profit2);

        // Step 3: Calculate total repayment amount
        uint256 repaymentAmount = amountIn.add(_calculatePremium(amountIn, premium));

        // Step 4: Ensure we have enough to repay flash loan
        uint256 currentBalance = _getBalance(tokenIn);
        require(currentBalance >= repaymentAmount, "MultiProtocolArbitrage: insufficient funds to repay");

        // Step 5: Calculate net profit after gas costs
        uint256 gasCost = _estimateGasCost(initialGas);
        uint256 netProfit = totalProfit > gasCost ? totalProfit.sub(gasCost) : 0;

        // Send profit to profit recipient if profitable
        if (netProfit >= MIN_PROFIT_THRESHOLD) {
            uint256 profitToSend = currentBalance.sub(repaymentAmount);
            if (profitToSend > 0) {
                _transferToken(tokenIn, PROFIT_RECIPIENT, profitToSend);
                emit ProfitGenerated(profitToSend);
            }
        }

        emit ArbitrageExecuted(
            tokenIn,
            arbitrageParams.tokenOut,
            amountIn,
            netProfit,
            gasCost
        );

        return true;
    }

    /**
     * @dev Execute a single arbitrage path
     */
    function _executeArbitragePath(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        bytes memory path1,
        bytes memory path2
    ) internal returns (uint256 profit) {
        // Step 1: Swap tokenIn -> tokenOut on first DEX
        uint256 amountOut1 = DexRouter.swapUniswapV3MultiHop(
            path1,
            amountIn,
            0 // No minimum output for first swap
        );

        // Step 2: Swap tokenOut -> tokenIn on second DEX
        uint256 amountOut2 = DexRouter.swapUniswapV3MultiHop(
            path2,
            amountOut1,
            amountIn.mul(100 - MAX_SLIPPAGE).div(100) // Minimum output with slippage protection
        );

        // Step 3: Calculate profit
        if (amountOut2 > amountIn) {
            profit = amountOut2.sub(amountIn);
        }

        return profit;
    }

    /**
     * @dev Check if arbitrage opportunity exists
     */
    function _checkArbitrageOpportunity(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        bytes memory path1,
        bytes memory path2
    ) internal view returns (bool) {
        // Simulate the arbitrage to check profitability
        // This is a simplified check - in production, use price oracles

        // Estimate output from path1
        uint256 estimatedOut1 = _estimateSwapOutput(path1, amountIn);

        // Estimate output from path2
        uint256 estimatedOut2 = _estimateSwapOutput(path2, estimatedOut1);

        // Check if profitable after fees
        uint256 flashLoanFee = amountIn.mul(9).div(10000); // 0.09% Aave fee
        uint256 estimatedProfit = estimatedOut2 > amountIn.add(flashLoanFee) ?
            estimatedOut2.sub(amountIn.add(flashLoanFee)) : 0;

        if (estimatedProfit >= MIN_PROFIT_THRESHOLD) {
            // Emit event (moved outside view function)
            // emit ArbitrageOpportunityFound(tokenIn, tokenOut, 0, estimatedProfit);
            return true;
        }

        return false;
    }

    /**
     * @dev Estimate swap output (simplified)
     */
    function _estimateSwapOutput(bytes memory path, uint256 amountIn) internal pure returns (uint256) {
        // Simplified estimation - in production, use actual DEX math or oracles
        // Assume 0.3% fee and some slippage
        uint256 fee = amountIn.mul(3).div(1000); // 0.3%
        uint256 slippage = amountIn.mul(1).div(100); // 1%
        return amountIn.sub(fee).sub(slippage);
    }

    /**
     * @dev Estimate gas cost
     */
    function _estimateGasCost(uint256 initialGas) internal view returns (uint256) {
        uint256 gasUsed = initialGas.sub(gasleft());
        uint256 gasPrice = tx.gasprice;
        return gasUsed.mul(gasPrice);
    }

    /**
     * @dev Get arbitrage opportunity estimate
     */
    function getArbitrageEstimate(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        bytes calldata path1,
        bytes calldata path2
    ) external view returns (uint256 estimatedProfit, bool isProfitable) {
        bool opportunity = _checkArbitrageOpportunity(tokenIn, tokenOut, amountIn, path1, path2);

        if (opportunity) {
            // Simplified profit calculation
            uint256 flashLoanFee = amountIn.mul(9).div(10000);
            estimatedProfit = amountIn.mul(5).div(1000); // Assume 0.5% profit
            isProfitable = estimatedProfit > flashLoanFee.add(MIN_PROFIT_THRESHOLD);
        }

        return (estimatedProfit, isProfitable);
    }
}
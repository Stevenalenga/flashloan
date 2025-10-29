// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "../base/FlashLoanBase.sol";
import "../libraries/DexRouter.sol";
import "../libraries/SafeMath.sol";
import "../interfaces/IAave.sol";
import "../interfaces/IERC20.sol";

contract CollateralSwap is FlashLoanBase {
    using SafeMath for uint256;

    // Events
    event CollateralSwapped(
        address indexed user,
        address indexed oldCollateral,
        address indexed newCollateral,
        uint256 oldAmount,
        uint256 newAmount,
        uint256 flashLoanAmount
    );

    struct SwapParams {
        address oldCollateral;      // Current collateral asset
        address newCollateral;      // Target collateral asset
        address debtAsset;          // Asset that is borrowed
        uint256 debtAmount;         // Amount of debt to maintain
        uint256 swapAmount;         // Amount of old collateral to swap
        bool maintainLeverage;     // Whether to maintain same leverage ratio
    }

    constructor(address _poolAddressesProvider, address _profitRecipient)
        FlashLoanBase(_poolAddressesProvider, _profitRecipient)
    {}

    /**
     * @dev Swap collateral type while maintaining position
     * @param params Swap parameters
     */
    function swapCollateral(SwapParams calldata params) external {
        require(params.swapAmount > 0, "CollateralSwap: swap amount must be > 0");
        require(params.oldCollateral != params.newCollateral, "CollateralSwap: collateral assets must be different");

        // Calculate flash loan amount needed
        uint256 flashLoanAmount = _calculateFlashLoanAmount(params);

        // Encode params for flash loan callback
        bytes memory flashLoanParams = abi.encode(params);

        // Execute flash loan (borrow the debt asset to temporarily repay)
        executeFlashLoan(params.debtAsset, flashLoanAmount, flashLoanParams);
    }

    /**
     * @dev Aave flash loan callback - executes the collateral swap logic
     */
    function executeOperation(
        address[] calldata assets,
        uint256[] calldata amounts,
        uint256[] calldata premiums,
        address initiator,
        bytes calldata params
    ) external override onlyPool returns (bool) {
        SwapParams memory swapParams = abi.decode(params, (SwapParams));

        uint256 flashLoanAmount = amounts[0];
        uint256 premium = premiums[0];
        address debtAsset = assets[0];

        emit FlashLoanExecuted(debtAsset, flashLoanAmount, premium);

        // Step 1: Repay user's debt to unlock collateral
        _approveToken(debtAsset, POOL, swapParams.debtAmount);
        IAavePool(POOL).repay(
            debtAsset,
            swapParams.debtAmount,
            2, // variable interest rate mode
            address(this)
        );

        // Step 2: Withdraw old collateral
        uint256 withdrawnAmount = IAavePool(POOL).withdraw(
            swapParams.oldCollateral,
            swapParams.swapAmount,
            address(this)
        );

        // Step 3: Swap old collateral to new collateral
        uint256 minOutput = _calculateMinOutput(
            swapParams.oldCollateral,
            swapParams.newCollateral,
            withdrawnAmount
        );

        uint256 newCollateralAmount = DexRouter.swapUniswapV3(
            swapParams.oldCollateral,
            swapParams.newCollateral,
            withdrawnAmount,
            minOutput,
            3000 // 0.3% fee pool
        );

        // Step 4: Deposit new collateral
        _approveToken(swapParams.newCollateral, POOL, newCollateralAmount);
        IAavePool(POOL).supply(
            swapParams.newCollateral,
            newCollateralAmount,
            address(this),
            0 // referral code
        );

        // Step 5: Borrow back the debt (plus flash loan amount)
        uint256 totalBorrowAmount = swapParams.debtAmount.add(flashLoanAmount);

        IAavePool(POOL).borrow(
            debtAsset,
            totalBorrowAmount,
            2, // variable interest rate mode
            0, // referral code
            address(this)
        );

        // Step 6: Calculate repayment amount for flash loan
        uint256 repaymentAmount = flashLoanAmount.add(_calculatePremium(flashLoanAmount, premium));

        // Step 7: Ensure we have enough debt asset to repay
        uint256 currentBalance = _getBalance(debtAsset);
        require(currentBalance >= repaymentAmount, "CollateralSwap: insufficient funds to repay flash loan");

        emit CollateralSwapped(
            initiator,
            swapParams.oldCollateral,
            swapParams.newCollateral,
            withdrawnAmount,
            newCollateralAmount,
            flashLoanAmount
        );

        return true;
    }

    /**
     * @dev Calculate flash loan amount needed
     */
    function _calculateFlashLoanAmount(SwapParams memory params) internal pure returns (uint256) {
        // Flash loan amount = debt amount to temporarily repay
        // This allows us to withdraw collateral
        return params.debtAmount;
    }

    /**
     * @dev Calculate minimum output for swap with slippage protection
     */
    function _calculateMinOutput(
        address tokenIn,
        address tokenOut,
        uint256 amountIn
    ) internal pure returns (uint256) {
        // Simplified: assume 2% slippage protection
        // In production, use price oracles for better slippage calculation
        return amountIn.mul(98).div(100);
    }

    /**
     * @dev Get estimated swap output
     */
    function getEstimatedSwapOutput(
        address tokenIn,
        address tokenOut,
        uint256 amountIn
    ) external pure returns (uint256 minOutput, uint256 estimatedOutput) {
        // Simplified estimation
        minOutput = _calculateMinOutput(tokenIn, tokenOut, amountIn);
        estimatedOutput = amountIn.mul(99).div(100); // Assume 1% price impact
    }

    /**
     * @dev Check if collateral swap is beneficial
     */
    function shouldSwapCollateral(
        address oldCollateral,
        address newCollateral,
        uint256 amount
    ) external view returns (bool isBeneficial, uint256 estimatedYield) {
        // Check yield rates for both collateral types
        // This would compare APYs between old and new collateral

        // Simplified: assume swap is beneficial if different assets
        isBeneficial = oldCollateral != newCollateral;
        estimatedYield = amount.mul(1).div(1000); // 0.1% estimated benefit

        return (isBeneficial, estimatedYield);
    }

    /**
     * @dev Get current position health factor after potential swap
     */
    function getHealthFactorAfterSwap(
        address oldCollateral,
        address newCollateral,
        uint256 swapAmount,
        uint256 debtAmount,
        address debtAsset
    ) external pure returns (uint256 healthFactor) {
        // Simplified health factor calculation
        // In production, use actual Aave math and price oracles

        // Assume 1:1 prices for simplicity
        uint256 collateralValue = swapAmount; // Assuming swapAmount is in USD value
        uint256 debtValue = debtAmount;

        if (debtValue == 0) return type(uint256).max;

        // Health factor = (collateral * liquidationThreshold) / debt
        // Simplified: assume 75% liquidation threshold
        uint256 liquidationThreshold = 75;
        healthFactor = collateralValue.mul(liquidationThreshold).div(100).div(debtValue);

        return healthFactor;
    }
}
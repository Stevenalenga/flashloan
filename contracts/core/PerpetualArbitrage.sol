// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "../base/FlashLoanBase.sol";
import "../libraries/SafeMath.sol";
import "../interfaces/IPerpetuals.sol";
import "../interfaces/IERC20.sol";

contract PerpetualArbitrage is FlashLoanBase {
    using SafeMath for uint256;

    // GMX contracts
    address public immutable GMX_POSITION_ROUTER;
    address public immutable GMX_VAULT;

    // Perpetual Protocol contracts
    address public immutable PERP_VAULT;
    address public immutable PERP_CLEARING_HOUSE;

    // Events
    event PerpetualArbitrageExecuted(
        address indexed token,
        uint256 amountIn,
        uint256 gmxPnL,
        uint256 perpPnL,
        uint256 netProfit
    );

    struct PerpetualParams {
        address indexToken;     // Token to trade (e.g., ETH, BTC)
        uint256 amountIn;       // Amount to flash loan
        uint256 gmxSize;        // Position size for GMX
        uint256 perpSize;       // Position size for Perp
        bool gmxIsLong;         // GMX position direction
        bool perpIsLong;        // Perp position direction (opposite to GMX)
        uint256 acceptablePrice; // Acceptable price for position
    }

    constructor(
        address _poolAddressesProvider,
        address _gmxPositionRouter,
        address _gmxVault,
        address _perpVault,
        address _perpClearingHouse,
        address _profitRecipient
    ) FlashLoanBase(_poolAddressesProvider, _profitRecipient) {
        GMX_POSITION_ROUTER = _gmxPositionRouter;
        GMX_VAULT = _gmxVault;
        PERP_VAULT = _perpVault;
        PERP_CLEARING_HOUSE = _perpClearingHouse;
    }

    /**
     * @dev Execute arbitrage between GMX and Perpetual Protocol
     * @param params Perpetual arbitrage parameters
     */
    function executePerpetualArbitrage(PerpetualParams calldata params) external {
        require(params.amountIn > 0, "PerpetualArbitrage: amount must be > 0");
        require(params.gmxSize > 0 && params.perpSize > 0, "PerpetualArbitrage: position sizes must be > 0");

        // Check for funding rate arbitrage opportunity
        bool opportunityExists = _checkFundingRateArbitrage(
            params.indexToken,
            params.gmxIsLong,
            params.perpIsLong
        );

        require(opportunityExists, "PerpetualArbitrage: no arbitrage opportunity");

        // Encode params for flash loan callback
        bytes memory flashLoanParams = abi.encode(params);

        // Execute flash loan (using USDC as collateral)
        address usdc = 0xa0B86a33e6441e88C5F2712C3E9B74F5b8B6e5e2; // USDC address (update for Sepolia)
        executeFlashLoan(usdc, params.amountIn, flashLoanParams);
    }

    /**
     * @dev Aave flash loan callback - executes the perpetual arbitrage logic
     */
    function executeOperation(
        address[] calldata assets,
        uint256[] calldata amounts,
        uint256[] calldata premiums,
        address initiator,
        bytes calldata params
    ) external override onlyPool returns (bool) {
        PerpetualParams memory perpParams = abi.decode(params, (PerpetualParams));

        uint256 amountIn = amounts[0];
        uint256 premium = premiums[0];
        address collateralAsset = assets[0];

        emit FlashLoanExecuted(collateralAsset, amountIn, premium);

        // Step 1: Open GMX position
        uint256 gmxPnL = _openGMXPosition(perpParams);

        // Step 2: Open Perpetual Protocol position (opposite direction)
        uint256 perpPnL = _openPerpPosition(perpParams);

        // Step 3: Close both positions and settle
        int256 netSettlement = _closePositionsAndSettle(perpParams);

        // Step 4: Calculate profits
        uint256 totalPnL = gmxPnL.add(perpPnL);
        uint256 repaymentAmount = amountIn.add(_calculatePremium(amountIn, premium));

        // Step 5: Ensure we have enough to repay
        uint256 currentBalance = _getBalance(collateralAsset);
        require(currentBalance >= repaymentAmount, "PerpetualArbitrage: insufficient funds to repay");

        // Step 6: Calculate net profit
        uint256 netProfit = currentBalance.sub(repaymentAmount);

        if (netProfit > 0) {
            _transferToken(collateralAsset, PROFIT_RECIPIENT, netProfit);
            emit ProfitGenerated(netProfit);
        }

        emit PerpetualArbitrageExecuted(
            perpParams.indexToken,
            amountIn,
            gmxPnL,
            perpPnL,
            netProfit
        );

        return true;
    }

    /**
     * @dev Open GMX position
     */
    function _openGMXPosition(PerpetualParams memory params) internal returns (uint256) {
        // Approve GMX position router
        _approveToken(params.indexToken, GMX_POSITION_ROUTER, params.amountIn);

        // Prepare path (collateral -> index token if needed)
        address[] memory path = new address[](2);
        path[0] = params.indexToken; // Assuming collateral is same as index token
        path[1] = params.indexToken;

        // Open position
        IGMXPositionRouter(GMX_POSITION_ROUTER).createIncreasePosition{value: 0}(
            path,
            params.indexToken,
            params.amountIn,
            0, // minOut
            params.gmxSize,
            params.gmxIsLong,
            params.acceptablePrice,
            300000, // executionFee (0.3 ETH in wei)
            bytes32(0), // referralCode
            address(this)
        );

        // Return estimated PnL (simplified)
        return _calculateGMXPnL(params.indexToken, params.gmxIsLong, params.gmxSize);
    }

    /**
     * @dev Open Perpetual Protocol position
     */
    function _openPerpPosition(PerpetualParams memory params) internal returns (uint256) {
        // Approve Perp vault
        _approveToken(params.indexToken, PERP_VAULT, params.amountIn);

        // Deposit to Perp vault
        IPerpetualProtocolVault(PERP_VAULT).deposit(params.indexToken, params.amountIn);

        // Open position (opposite direction to GMX)
        IPerpetualProtocolClearingHouse(PERP_CLEARING_HOUSE).openPosition(
            params.indexToken,
            !params.perpIsLong, // opposite to perpIsLong flag
            false, // isExactInput
            params.perpSize,
            0, // oppositeAmountBound
            block.timestamp + 300, // deadline
            0, // sqrtPriceLimitX96
            bytes32(0) // referralCode
        );

        // Return estimated PnL (simplified)
        return _calculatePerpPnL(params.indexToken, params.perpIsLong, params.perpSize);
    }

    /**
     * @dev Close positions and settle
     */
    function _closePositionsAndSettle(PerpetualParams memory params) internal returns (int256) {
        // Close GMX position
        _closeGMXPosition(params);

        // Close Perp position
        _closePerpPosition(params);

        // Calculate net settlement (simplified)
        return 0; // In production, calculate actual PnL
    }

    /**
     * @dev Close GMX position
     */
    function _closeGMXPosition(PerpetualParams memory params) internal {
        address[] memory path = new address[](2);
        path[0] = params.indexToken;
        path[1] = params.indexToken;

        IGMXPositionRouter(GMX_POSITION_ROUTER).createDecreasePosition{value: 0}(
            path,
            params.indexToken,
            0, // collateralDelta
            params.gmxSize,
            params.gmxIsLong,
            address(this),
            params.acceptablePrice,
            0, // minOut
            300000, // executionFee
            false, // withdrawETH
            address(this)
        );
    }

    /**
     * @dev Close Perp position
     */
    function _closePerpPosition(PerpetualParams memory params) internal {
        IPerpetualProtocolClearingHouse(PERP_CLEARING_HOUSE).closePosition(
            params.indexToken,
            0, // oppositeAmountBound
            block.timestamp + 300, // deadline
            0, // sqrtPriceLimitX96
            bytes32(0) // referralCode
        );
    }

    /**
     * @dev Check for funding rate arbitrage opportunity
     */
    function _checkFundingRateArbitrage(
        address token,
        bool gmxIsLong,
        bool perpIsLong
    ) internal view returns (bool) {
        // Get funding rates from both protocols
        int256 gmxFundingRate = _getGMXFundingRate(token, gmxIsLong);
        int256 perpFundingRate = _getPerpFundingRate(token, perpIsLong);

        // Check if there's a meaningful difference
        int256 rateDiff = gmxFundingRate - perpFundingRate;
        uint256 absRateDiff = rateDiff < 0 ? uint256(-rateDiff) : uint256(rateDiff);

        // Minimum arbitrage threshold (0.01% per day)
        return absRateDiff > 1e14; // 0.01% in wei
    }

    /**
     * @dev Get GMX funding rate (simplified)
     */
    function _getGMXFundingRate(address token, bool isLong) internal view returns (int256) {
        // In production, query GMX vault for actual funding rates
        return isLong ? int256(1e15) : int256(-1e15); // ±0.1% placeholder
    }

    /**
     * @dev Get Perp funding rate (simplified)
     */
    function _getPerpFundingRate(address token, bool isLong) internal view returns (int256) {
        // In production, query Perp protocol for actual funding rates
        return isLong ? int256(-1e15) : int256(1e15); // Opposite of GMX placeholder
    }

    /**
     * @dev Calculate GMX PnL (simplified)
     */
    function _calculateGMXPnL(address token, bool isLong, uint256 size) internal view returns (uint256) {
        // Simplified PnL calculation
        // In production, calculate based on entry/exit prices
        return size.mul(1).div(1000); // Assume 0.1% profit
    }

    /**
     * @dev Calculate Perp PnL (simplified)
     */
    function _calculatePerpPnL(address token, bool isLong, uint256 size) internal view returns (uint256) {
        // Simplified PnL calculation
        // In production, calculate based on entry/exit prices
        return size.mul(1).div(1000); // Assume 0.1% profit
    }

    /**
     * @dev Get funding rate difference
     */
    function getFundingRateDifference(
        address token,
        bool gmxIsLong,
        bool perpIsLong
    ) external view returns (int256 difference, bool isArbitrageOpportunity) {
        int256 gmxRate = _getGMXFundingRate(token, gmxIsLong);
        int256 perpRate = _getPerpFundingRate(token, perpIsLong);

        difference = gmxRate - perpRate;
        isArbitrageOpportunity = _checkFundingRateArbitrage(token, gmxIsLong, perpIsLong);

        return (difference, isArbitrageOpportunity);
    }
}
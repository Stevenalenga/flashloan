// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "../base/FlashLoanBase.sol";
import "../libraries/DexRouter.sol";
import "../libraries/SafeMath.sol";
import "../interfaces/IAave.sol";
import "../interfaces/IERC20.sol";

contract LiquidationBot is FlashLoanBase {
    using SafeMath for uint256;

    // Aave protocol data provider for health factor checks
    address public immutable DATA_PROVIDER;

    // Events
    event LiquidationExecuted(
        address indexed user,
        address indexed collateralAsset,
        address indexed debtAsset,
        uint256 debtToCover,
        uint256 liquidatedCollateralAmount,
        uint256 profit
    );

    struct LiquidationParams {
        address user;           // User to liquidate
        address collateralAsset; // Asset to seize
        address debtAsset;      // Asset to repay
        uint256 debtToCover;    // Amount of debt to repay
        bool receiveAToken;     // Whether to receive aTokens or underlying
    }

    constructor(
        address _poolAddressesProvider,
        address _dataProvider,
        address _profitRecipient
    ) FlashLoanBase(_poolAddressesProvider, _profitRecipient) {
        DATA_PROVIDER = _dataProvider;
    }

    /**
     * @dev Execute liquidation using flash loan
     * @param params Liquidation parameters
     */
    function executeLiquidation(LiquidationParams calldata params) external {
        require(params.debtToCover > 0, "LiquidationBot: debt to cover must be > 0");

        // Check if position is liquidatable (health factor < 1)
        (uint256 healthFactor, , , , , ) = _getUserAccountData(params.user);
        require(healthFactor < 1e18, "LiquidationBot: position not liquidatable");

        // Encode params for flash loan callback
        bytes memory flashLoanParams = abi.encode(params);

        // Execute flash loan for the debt asset
        executeFlashLoan(params.debtAsset, params.debtToCover, flashLoanParams);
    }

    /**
     * @dev Aave flash loan callback - executes the liquidation logic
     */
    function executeOperation(
        address[] calldata assets,
        uint256[] calldata amounts,
        uint256[] calldata premiums,
        address initiator,
        bytes calldata params
    ) external override onlyPool returns (bool) {
        LiquidationParams memory liquidationParams = abi.decode(params, (LiquidationParams));

        uint256 debtAmount = amounts[0];
        uint256 premium = premiums[0];
        address debtAsset = assets[0];

        emit FlashLoanExecuted(debtAsset, debtAmount, premium);

        // Step 1: Approve Aave pool to spend the debt tokens
        _approveToken(debtAsset, POOL, debtAmount);

        // Step 2: Execute liquidation call
        IAavePool(POOL).liquidationCall(
            liquidationParams.collateralAsset,
            liquidationParams.debtAsset,
            liquidationParams.user,
            liquidationParams.debtToCover,
            liquidationParams.receiveAToken
        );

        // Step 3: Calculate received collateral amount
        uint256 collateralBalance = _getBalance(liquidationParams.collateralAsset);

        // Step 4: Swap collateral to debt asset to repay flash loan
        uint256 amountToRepay = debtAmount.add(_calculatePremium(debtAmount, premium));

        if (liquidationParams.collateralAsset != debtAsset) {
            // Swap collateral to debt asset
            uint256 swappedAmount = DexRouter.swapUniswapV3(
                liquidationParams.collateralAsset,
                debtAsset,
                collateralBalance,
                amountToRepay, // Minimum output to cover repayment
                3000 // 0.3% fee pool
            );

            require(swappedAmount >= amountToRepay, "LiquidationBot: insufficient funds to repay");

            // Calculate profit (remaining tokens after repayment)
            uint256 profit = swappedAmount.sub(amountToRepay);
            if (profit > 0) {
                // Send profit to profit recipient
                _transferToken(debtAsset, PROFIT_RECIPIENT, profit);
                emit ProfitGenerated(profit);
            }
        } else {
            // If collateral and debt are same asset, check if we have enough
            require(collateralBalance >= amountToRepay, "LiquidationBot: insufficient collateral to repay");

            uint256 profit = collateralBalance.sub(amountToRepay);
            if (profit > 0) {
                _transferToken(debtAsset, PROFIT_RECIPIENT, profit);
                emit ProfitGenerated(profit);
            }
        }

        emit LiquidationExecuted(
            liquidationParams.user,
            liquidationParams.collateralAsset,
            liquidationParams.debtAsset,
            liquidationParams.debtToCover,
            collateralBalance,
            _getBalance(debtAsset) > amountToRepay ? _getBalance(debtAsset).sub(amountToRepay) : 0
        );

        return true;
    }

    /**
     * @dev Get user account data from Aave
     */
    function _getUserAccountData(address user)
        internal
        view
        returns (
            uint256 totalCollateralBase,
            uint256 totalDebtBase,
            uint256 availableBorrowsBase,
            uint256 currentLiquidationThreshold,
            uint256 ltv,
            uint256 healthFactor
        )
    {
        // This would call Aave's protocol data provider
        // For now, return mock data - in production, integrate with actual data provider
        return (0, 0, 0, 0, 0, 0);
    }

    /**
     * @dev Check if a position is liquidatable
     */
    function isLiquidatable(address user) external view returns (bool) {
        (, , , , , uint256 healthFactor) = _getUserAccountData(user);
        return healthFactor < 1e18;
    }

    /**
     * @dev Get liquidation bonus for an asset pair
     */
    function getLiquidationBonus(
        address collateralAsset,
        address debtAsset
    ) external pure returns (uint256) {
        // Aave liquidation bonus is typically 5-10%
        // This would be fetched from Aave's configuration
        return 10500; // 5% bonus (105% of debt value)
    }

    // Add liquidationCall function to IAave interface (this should be in the interface file)
    // function liquidationCall(
    //     address collateralAsset,
    //     address debtAsset,
    //     address user,
    //     uint256 debtToCover,
    //     bool receiveAToken
    // ) external;
}
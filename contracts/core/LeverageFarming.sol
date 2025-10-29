// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "../base/FlashLoanBase.sol";
import "../libraries/DexRouter.sol";
import "../libraries/SafeMath.sol";
import "../interfaces/IAave.sol";
import "../interfaces/IERC20.sol";

contract LeverageFarming is FlashLoanBase {
    using SafeMath for uint256;

    // Target leverage ratio (e.g., 3x = 300)
    uint256 public constant TARGET_LEVERAGE = 300;

    // Maximum leverage allowed
    uint256 public constant MAX_LEVERAGE = 500;

    // Events
    event LeveragePositionOpened(
        address indexed user,
        address indexed collateralAsset,
        address indexed borrowAsset,
        uint256 flashLoanAmount,
        uint256 finalLeverage
    );

    event LeveragePositionClosed(
        address indexed user,
        uint256 profit,
        uint256 loss
    );

    struct LeverageParams {
        address collateralAsset;    // Asset to use as collateral (e.g., USDC)
        address borrowAsset;        // Asset to borrow and swap (e.g., ETH)
        uint256 initialAmount;      // Initial amount to deposit
        uint256 leverageRatio;      // Desired leverage ratio (100 = 1x, 200 = 2x, etc.)
        bool isLong;               // Long or short position
    }

    constructor(address _poolAddressesProvider, address _profitRecipient)
        FlashLoanBase(_poolAddressesProvider, _profitRecipient)
    {}

    /**
     * @dev Open a leveraged farming position
     * @param params Leverage parameters
     */
    function openLeveragedPosition(LeverageParams calldata params) external {
        require(params.leverageRatio >= 100 && params.leverageRatio <= MAX_LEVERAGE, "LeverageFarming: invalid leverage ratio");
        require(params.initialAmount > 0, "LeverageFarming: initial amount must be > 0");

        // Calculate flash loan amount needed
        uint256 flashLoanAmount = params.initialAmount.mul(params.leverageRatio.sub(100)).div(100);

        // Encode params for flash loan callback
        bytes memory flashLoanParams = abi.encode(params);

        // Execute flash loan
        executeFlashLoan(params.collateralAsset, flashLoanAmount, flashLoanParams);
    }

    /**
     * @dev Aave flash loan callback - executes the leverage logic
     */
    function executeOperation(
        address[] calldata assets,
        uint256[] calldata amounts,
        uint256[] calldata premiums,
        address initiator,
        bytes calldata params
    ) external override onlyPool returns (bool) {
        LeverageParams memory leverageParams = abi.decode(params, (LeverageParams));

        uint256 flashLoanAmount = amounts[0];
        uint256 premium = premiums[0];
        address collateralAsset = assets[0];

        emit FlashLoanExecuted(collateralAsset, flashLoanAmount, premium);

        // Step 1: Total collateral = initial deposit + flash loan
        uint256 totalCollateral = leverageParams.initialAmount.add(flashLoanAmount);

        // Step 2: Approve Aave pool to spend collateral
        _approveToken(collateralAsset, POOL, totalCollateral);

        // Step 3: Supply total collateral to Aave
        IAavePool(POOL).supply(
            collateralAsset,
            totalCollateral,
            address(this),
            0 // referral code
        );

        // Step 4: Calculate borrow amount (based on leverage ratio)
        // For 3x leverage: borrow 2x the initial amount
        uint256 borrowAmount = leverageParams.initialAmount.mul(leverageParams.leverageRatio.sub(100)).div(100);

        // Step 5: Borrow the target asset
        IAavePool(POOL).borrow(
            leverageParams.borrowAsset,
            borrowAmount,
            2, // variable interest rate
            0, // referral code
            address(this)
        );

        // Step 6: If it's a long position, swap borrowed asset back to collateral asset
        if (leverageParams.isLong) {
            uint256 amountToSwap = borrowAmount;

            // Calculate minimum output with slippage protection (2%)
            uint256 minOutput = amountToSwap.mul(98).div(100);

            // Swap borrowed asset to collateral asset
            uint256 swappedAmount = DexRouter.swapUniswapV3(
                leverageParams.borrowAsset,
                collateralAsset,
                amountToSwap,
                minOutput,
                3000 // 0.3% fee pool
            );

            // Step 7: Supply additional collateral to increase leverage
            _approveToken(collateralAsset, POOL, swappedAmount);
            IAavePool(POOL).supply(
                collateralAsset,
                swappedAmount,
                address(this),
                0
            );

            // Step 8: Borrow more to reach target leverage
            uint256 additionalBorrow = _calculateAdditionalBorrow(
                totalCollateral.add(swappedAmount),
                leverageParams.leverageRatio,
                leverageParams.borrowAsset
            );

            if (additionalBorrow > 0) {
                IAavePool(POOL).borrow(
                    leverageParams.borrowAsset,
                    additionalBorrow,
                    2,
                    0,
                    address(this)
                );
            }
        }

        // Step 9: Calculate final leverage achieved
        uint256 finalLeverage = _calculateCurrentLeverage(collateralAsset, leverageParams.borrowAsset);

        // Step 10: Calculate repayment amount (flash loan + premium)
        uint256 repaymentAmount = flashLoanAmount.add(_calculatePremium(flashLoanAmount, premium));

        // Step 11: Ensure we have enough collateral asset to repay
        uint256 currentBalance = _getBalance(collateralAsset);
        require(currentBalance >= repaymentAmount, "LeverageFarming: insufficient funds to repay flash loan");

        emit LeveragePositionOpened(
            initiator,
            collateralAsset,
            leverageParams.borrowAsset,
            flashLoanAmount,
            finalLeverage
        );

        return true;
    }

    /**
     * @dev Close leveraged position and repay flash loan
     */
    function closeLeveragedPosition(
        address collateralAsset,
        address borrowAsset,
        uint256 flashLoanAmount
    ) external {
        // This would implement position closing logic
        // For now, just repay the flash loan amount
        uint256 repaymentAmount = flashLoanAmount.add(_calculatePremium(flashLoanAmount, 9)); // 0.09% premium

        require(_getBalance(collateralAsset) >= repaymentAmount, "LeverageFarming: insufficient balance");

        // Transfer repayment to pool (this would be called by Aave)
        _transferToken(collateralAsset, POOL, repaymentAmount);
    }

    /**
     * @dev Calculate additional borrow amount to reach target leverage
     */
    function _calculateAdditionalBorrow(
        uint256 totalCollateral,
        uint256 targetLeverage,
        address borrowAsset
    ) internal view returns (uint256) {
        // Simplified calculation - in production, use price oracles
        // For now, assume 1:1 ratio for simplicity
        uint256 maxBorrow = totalCollateral.mul(targetLeverage.sub(100)).div(100);
        uint256 currentBorrow = _getBalance(borrowAsset);

        if (maxBorrow > currentBorrow) {
            return maxBorrow.sub(currentBorrow);
        }
        return 0;
    }

    /**
     * @dev Calculate current leverage ratio
     */
    function _calculateCurrentLeverage(
        address collateralAsset,
        address borrowAsset
    ) internal view returns (uint256) {
        uint256 collateralBalance = _getBalance(collateralAsset);
        uint256 borrowBalance = _getBalance(borrowAsset);

        if (borrowBalance == 0) return 100; // 1x leverage

        // Leverage = (collateral + borrowed value) / collateral
        // Simplified: assume 1:1 ratio
        return collateralBalance.add(borrowBalance).mul(100).div(collateralBalance);
    }

    /**
     * @dev Get current position leverage
     */
    function getCurrentLeverage(
        address collateralAsset,
        address borrowAsset
    ) external view returns (uint256) {
        return _calculateCurrentLeverage(collateralAsset, borrowAsset);
    }
}
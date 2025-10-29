// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "../interfaces/IAave.sol";
import "../interfaces/IERC20.sol";

abstract contract FlashLoanBase is IAaveFlashLoanReceiver {
    address public immutable POOL_ADDRESSES_PROVIDER;
    address public immutable POOL;

    // Profit recipient address (configurable)
    address public immutable PROFIT_RECIPIENT;

    // Events
    event FlashLoanExecuted(address indexed asset, uint256 amount, uint256 premium);
    event ProfitGenerated(uint256 amount);

    constructor(address _poolAddressesProvider, address _profitRecipient) {
        POOL_ADDRESSES_PROVIDER = _poolAddressesProvider;
        PROFIT_RECIPIENT = _profitRecipient;
        POOL = IAavePoolAddressesProvider(_poolAddressesProvider).getPool();
    }

    /**
     * @dev Execute flash loan
     * @param asset The address of the asset to flash loan
     * @param amount The amount to flash loan
     * @param params Additional parameters for the flash loan operation
     */
    function executeFlashLoan(
        address asset,
        uint256 amount,
        bytes memory params
    ) public {
        require(amount > 0, "FlashLoanBase: amount must be > 0");

        address[] memory assets = new address[](1);
        assets[0] = asset;

        uint256[] memory amounts = new uint256[](1);
        amounts[0] = amount;

        uint256[] memory modes = new uint256[](1);
        modes[0] = 0; // 0 = no debt, 1 = stable, 2 = variable

        IAavePool(POOL).flashLoan(
            address(this),
            assets,
            amounts,
            modes,
            address(this),
            params,
            0 // referral code
        );
    }

    /**
     * @dev Aave flash loan callback - must be implemented by child contracts
     */
    function executeOperation(
        address[] calldata assets,
        uint256[] calldata amounts,
        uint256[] calldata premiums,
        address initiator,
        bytes calldata params
    ) external virtual override returns (bool);

    /**
     * @dev Approve token spending
     */
    function _approveToken(address token, address spender, uint256 amount) internal {
        IERC20(token).approve(spender, amount);
    }

    /**
     * @dev Transfer tokens
     */
    function _transferToken(address token, address to, uint256 amount) internal {
        IERC20(token).transfer(to, amount);
    }

    /**
     * @dev Get token balance
     */
    function _getBalance(address token) internal view returns (uint256) {
        return IERC20(token).balanceOf(address(this));
    }

    /**
     * @dev Calculate flash loan premium
     */
    function _calculatePremium(uint256 amount, uint256 premium) internal pure returns (uint256) {
        return (amount * premium) / 10000; // Aave premium is in basis points
    }

    /**
     * @dev Only allow pool to call executeOperation
     */
    modifier onlyPool() {
        require(msg.sender == POOL, "FlashLoanBase: caller must be pool");
        _;
    }
}
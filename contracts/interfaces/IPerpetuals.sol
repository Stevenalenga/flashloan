// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

interface IGMXPositionRouter {
    function createIncreasePosition(
        address[] memory _path,
        address _indexToken,
        uint256 _amountIn,
        uint256 _minOut,
        uint256 _sizeDelta,
        bool _isLong,
        uint256 _acceptablePrice,
        uint256 _executionFee,
        bytes32 _referralCode,
        address _callbackTarget
    ) external payable;

    function createDecreasePosition(
        address[] memory _path,
        address _indexToken,
        uint256 _collateralDelta,
        uint256 _sizeDelta,
        bool _isLong,
        address _receiver,
        uint256 _acceptablePrice,
        uint256 _minOut,
        uint256 _executionFee,
        bool _withdrawETH,
        address _callbackTarget
    ) external payable;
}

interface IGMXVault {
    function getPosition(
        address _account,
        address _collateralToken,
        address _indexToken,
        bool _isLong
    ) external view returns (uint256, uint256, uint256, uint256, uint256, uint256, bool, uint256);
}

interface IPerpetualProtocolVault {
    function deposit(address token, uint256 amount) external;
    function withdraw(address token, uint256 amount) external;
}

interface IPerpetualProtocolClearingHouse {
    function openPosition(
        address baseToken,
        bool isBaseToQuote,
        bool isExactInput,
        uint256 amount,
        uint256 oppositeAmountBound,
        uint256 deadline,
        uint256 sqrtPriceLimitX96,
        bytes32 referralCode
    ) external returns (uint256 base, uint256 quote);

    function closePosition(
        address baseToken,
        uint256 oppositeAmountBound,
        uint256 deadline,
        uint256 sqrtPriceLimitX96,
        bytes32 referralCode
    ) external returns (uint256 base, uint256 quote);
}
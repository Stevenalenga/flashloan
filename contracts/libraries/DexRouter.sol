// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "../interfaces/IUniswapV3.sol";
import "../interfaces/IERC20.sol";

library DexRouter {
    address public constant UNISWAP_V3_ROUTER = 0xE592427A0AEce92De3Edee1F18E0157C05861564; // Uniswap V3 Router on Ethereum
    address public constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2; // WETH on Ethereum

    // Sepolia addresses (update these for Sepolia testnet)
    address public constant SEPOLIA_UNISWAP_V3_ROUTER = 0x3bFA4769FB09eefC5a80d6E87c3B9C650f7Ae48E; // Uniswap V3 Router on Sepolia
    address public constant SEPOLIA_WETH = 0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14; // WETH on Sepolia

    /**
     * @dev Swap tokens using Uniswap V3
     * @param tokenIn Input token address
     * @param tokenOut Output token address
     * @param amountIn Amount of input token
     * @param amountOutMin Minimum amount of output token
     * @param fee Pool fee (500, 3000, 10000)
     * @return amountOut Actual amount of output token received
     */
    function swapUniswapV3(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 amountOutMin,
        uint24 fee
    ) internal returns (uint256 amountOut) {
        address router = _getRouter();

        // Approve router to spend tokens
        IERC20(tokenIn).approve(router, amountIn);

        IUniswapV3Router.ExactInputSingleParams memory params = IUniswapV3Router.ExactInputSingleParams({
            tokenIn: tokenIn,
            tokenOut: tokenOut,
            fee: fee,
            recipient: address(this),
            deadline: block.timestamp + 300, // 5 minutes
            amountIn: amountIn,
            amountOutMinimum: amountOutMin,
            sqrtPriceLimitX96: 0
        });

        return IUniswapV3Router(router).exactInputSingle(params);
    }

    /**
     * @dev Multi-hop swap using Uniswap V3
     * @param path Encoded swap path
     * @param amountIn Amount of input token
     * @param amountOutMin Minimum amount of output token
     * @return amountOut Actual amount of output token received
     */
    function swapUniswapV3MultiHop(
        bytes memory path,
        uint256 amountIn,
        uint256 amountOutMin
    ) internal returns (uint256 amountOut) {
        address router = _getRouter();

        // Approve router to spend tokens
        address tokenIn = _decodeFirstToken(path);
        IERC20(tokenIn).approve(router, amountIn);

        IUniswapV3Router.ExactInputParams memory params = IUniswapV3Router.ExactInputParams({
            path: path,
            recipient: address(this),
            deadline: block.timestamp + 300,
            amountIn: amountIn,
            amountOutMinimum: amountOutMin
        });

        return IUniswapV3Router(router).exactInput(params);
    }

    /**
     * @dev Get the appropriate router address based on network
     */
    function _getRouter() private view returns (address) {
        // For Sepolia testnet
        if (block.chainid == 11155111) {
            return SEPOLIA_UNISWAP_V3_ROUTER;
        }
        // For mainnet
        return UNISWAP_V3_ROUTER;
    }

    /**
     * @dev Decode the first token from a Uniswap path
     */
    function _decodeFirstToken(bytes memory path) private pure returns (address) {
        require(path.length >= 20, "DexRouter: invalid path");
        address token;
        assembly {
            token := mload(add(path, 20))
        }
        return token;
    }

    /**
     * @dev Wrap ETH to WETH
     */
    function wrapETH(uint256 amount) internal {
        address weth = _getWETH();
        IWETH(weth).deposit{value: amount}();
    }

    /**
     * @dev Unwrap WETH to ETH
     */
    function unwrapETH(uint256 amount) internal {
        address weth = _getWETH();
        IWETH(weth).withdraw(amount);
    }

    /**
     * @dev Get WETH address based on network
     */
    function _getWETH() private view returns (address) {
        if (block.chainid == 11155111) {
            return SEPOLIA_WETH;
        }
        return WETH;
    }
}
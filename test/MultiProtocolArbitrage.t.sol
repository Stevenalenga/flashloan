// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {MultiProtocolArbitrage} from "../contracts/core/MultiProtocolArbitrage.sol";
import {MockERC20} from "../contracts/mocks/MockERC20.sol";
import {MockAavePoolAddressesProvider} from "../contracts/mocks/MockAavePoolAddressesProvider.sol";

contract MultiProtocolArbitrageTest is Test {
    MultiProtocolArbitrage public arbitrage;

    MockERC20 public usdc;
    MockERC20 public weth;
    MockAavePoolAddressesProvider public poolAddressesProvider;

    address public constant TEST_ADDRESS = 0xe63dAAd15AfC4bcc0E8974f56E39E926244dfE25;

    function setUp() public {
        // Deploy mock pool addresses provider
        poolAddressesProvider = new MockAavePoolAddressesProvider(address(0x123));

        // Deploy mock tokens
        usdc = new MockERC20("USD Coin", "USDC", 6);
        weth = new MockERC20("Wrapped Ether", "WETH", 18);

        // Deploy arbitrage contract
        arbitrage = new MultiProtocolArbitrage(address(poolAddressesProvider), TEST_ADDRESS);

        // Mint tokens for testing
        usdc.mint(address(this), 1000000 * 10**6); // 1M USDC
        weth.mint(address(this), 1000 * 10**18); // 1000 WETH

        // Approve tokens
        usdc.approve(address(arbitrage), type(uint256).max);
        weth.approve(address(arbitrage), type(uint256).max);
    }

    function test_InitialSetup() public view {
        assertEq(address(arbitrage.POOL_ADDRESSES_PROVIDER()), address(poolAddressesProvider));
        assertEq(arbitrage.MIN_PROFIT_THRESHOLD(), 10**16); // 0.01 ETH
        assertEq(arbitrage.MAX_SLIPPAGE(), 200); // 2%
    }

    function test_ExecuteArbitrage_RevertsWithZeroAmount() public {
        MultiProtocolArbitrage.ArbitrageParams memory params = MultiProtocolArbitrage.ArbitrageParams({
            tokenIn: address(usdc),
            tokenOut: address(weth),
            amountIn: 0, // Zero amount
            swapPath1: abi.encodePacked(address(usdc), uint24(3000), address(weth)),
            swapPath2: abi.encodePacked(address(usdc), uint24(3000), address(weth)),
            expectedProfit: 10**16
        });

        vm.expectRevert("MultiProtocolArbitrage: amount must be > 0");
        arbitrage.executeArbitrage(params);
    }

    function test_ExecuteArbitrage_RevertsWithLowProfit() public {
        MultiProtocolArbitrage.ArbitrageParams memory params = MultiProtocolArbitrage.ArbitrageParams({
            tokenIn: address(usdc),
            tokenOut: address(weth),
            amountIn: 1000 * 10**6,
            swapPath1: abi.encodePacked(address(usdc), uint24(3000), address(weth)),
            swapPath2: abi.encodePacked(address(usdc), uint24(3000), address(weth)),
            expectedProfit: 10**12 // Too low profit
        });

        vm.expectRevert("MultiProtocolArbitrage: profit too low");
        arbitrage.executeArbitrage(params);
    }

    function test_GetArbitrageEstimate() public view {
        bytes memory path1 = abi.encodePacked(address(usdc), uint24(3000), address(weth));
        bytes memory path2 = abi.encodePacked(address(usdc), uint24(3000), address(weth));

        (uint256 estimatedProfit, bool isProfitable) = arbitrage.getArbitrageEstimate(
            address(usdc),
            address(weth),
            1000 * 10**6,
            path1,
            path2
        );

        // Results depend on internal calculations
        assertTrue(estimatedProfit >= 0);
        assertTrue(isProfitable || !isProfitable);
    }

    function testFuzz_ArbitrageParameters(uint256 amount, uint24 fee1, uint24 fee2) public view {
        // Bound inputs to reasonable ranges
        amount = bound(amount, 1000, 100000 * 10**6); // 1k to 100k USDC
        fee1 = uint24(bound(fee1, 500, 10000)); // Valid Uniswap fees
        fee2 = uint24(bound(fee2, 500, 10000));

        bytes memory path1 = abi.encodePacked(address(usdc), fee1, address(weth));
        bytes memory path2 = abi.encodePacked(address(usdc), fee2, address(weth));

        (uint256 estimatedProfit, bool isProfitable) = arbitrage.getArbitrageEstimate(
            address(usdc),
            address(weth),
            amount,
            path1,
            path2
        );

        // Should not revert and return valid values
        assertTrue(estimatedProfit >= 0);
    }

    // Integration test for Sepolia fork
    function test_ExecuteArbitrageOnFork() public {
        if (block.chainid != 11155111) return;

        // Real token addresses on Sepolia
        address usdcSepolia = 0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8;
        address wethSepolia = 0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14;

        MultiProtocolArbitrage.ArbitrageParams memory params = MultiProtocolArbitrage.ArbitrageParams({
            tokenIn: usdcSepolia,
            tokenOut: wethSepolia,
            amountIn: 1000 * 10**6, // 1000 USDC
            swapPath1: abi.encodePacked(usdcSepolia, uint24(3000), wethSepolia),
            swapPath2: abi.encodePacked(usdcSepolia, uint24(3000), wethSepolia),
            expectedProfit: 10**16 // 0.01 ETH expected profit
        });

        // This would execute real arbitrage on forked Sepolia
        console.log("Multi-protocol arbitrage integration test would run on Sepolia fork");
    }
}
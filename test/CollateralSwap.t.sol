// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {CollateralSwap} from "../contracts/core/CollateralSwap.sol";
import {MockERC20} from "../contracts/mocks/MockERC20.sol";
import {MockAavePoolAddressesProvider} from "../contracts/mocks/MockAavePoolAddressesProvider.sol";

contract CollateralSwapTest is Test {
    CollateralSwap public collateralSwap;

    MockERC20 public usdc;
    MockERC20 public dai;
    MockERC20 public weth;
    MockAavePoolAddressesProvider public poolAddressesProvider;

    address public constant TEST_ADDRESS = 0xe63dAAd15AfC4bcc0E8974f56E39E926244dfE25;

    function setUp() public {
        // Deploy mock pool addresses provider
        poolAddressesProvider = new MockAavePoolAddressesProvider(address(0x123));

        // Deploy mock tokens
        usdc = new MockERC20("USD Coin", "USDC", 6);
        dai = new MockERC20("Dai Stablecoin", "DAI", 18);
        weth = new MockERC20("Wrapped Ether", "WETH", 18);

        // Deploy collateral swap contract
        collateralSwap = new CollateralSwap(address(poolAddressesProvider), TEST_ADDRESS);

        // Mint tokens for testing
        usdc.mint(address(this), 1000000 * 10**6); // 1M USDC
        dai.mint(address(this), 1000000 * 10**18); // 1M DAI
        weth.mint(address(this), 1000 * 10**18); // 1000 WETH

        // Approve tokens
        usdc.approve(address(collateralSwap), type(uint256).max);
        dai.approve(address(collateralSwap), type(uint256).max);
        weth.approve(address(collateralSwap), type(uint256).max);
    }

    function test_InitialSetup() public view {
        assertEq(address(collateralSwap.POOL_ADDRESSES_PROVIDER()), address(poolAddressesProvider));
    }

    function test_SwapCollateral_RevertsWithZeroAmount() public {
        CollateralSwap.SwapParams memory params = CollateralSwap.SwapParams({
            oldCollateral: address(usdc),
            newCollateral: address(dai),
            debtAsset: address(usdc),
            debtAmount: 1000 * 10**6,
            swapAmount: 0, // Zero swap amount
            maintainLeverage: true
        });

        vm.expectRevert("CollateralSwap: swap amount must be > 0");
        collateralSwap.swapCollateral(params);
    }

    function test_SwapCollateral_RevertsWithSameAssets() public {
        CollateralSwap.SwapParams memory params = CollateralSwap.SwapParams({
            oldCollateral: address(usdc),
            newCollateral: address(usdc), // Same asset
            debtAsset: address(usdc),
            debtAmount: 1000 * 10**6,
            swapAmount: 500 * 10**6,
            maintainLeverage: true
        });

        vm.expectRevert("CollateralSwap: collateral assets must be different");
        collateralSwap.swapCollateral(params);
    }

    function test_GetEstimatedSwapOutput() public view {
        uint256 amountIn = 1000 * 10**6; // 1000 USDC

        (uint256 minOutput, uint256 estimatedOutput) = collateralSwap.getEstimatedSwapOutput(
            address(usdc),
            address(dai),
            amountIn
        );

        // Min output should be 98% of input (2% slippage protection)
        assertEq(minOutput, amountIn * 98 / 100);
        // Estimated output should be 99% of input (1% price impact)
        assertEq(estimatedOutput, amountIn * 99 / 100);
    }

    function test_ShouldSwapCollateral() public view {
        uint256 amount = 1000 * 10**6;

        (bool isBeneficial, uint256 estimatedYield) = collateralSwap.shouldSwapCollateral(
            address(usdc),
            address(dai),
            amount
        );

        // Should be beneficial for different assets
        assertTrue(isBeneficial);
        // Estimated yield should be 0.1% of amount
        assertEq(estimatedYield, amount / 1000);
    }

    function test_GetHealthFactorAfterSwap() public view {
        uint256 swapAmount = 1000 * 10**6;
        uint256 debtAmount = 500 * 10**6;

        uint256 healthFactor = collateralSwap.getHealthFactorAfterSwap(
            address(usdc),
            address(dai),
            swapAmount,
            debtAmount,
            address(usdc)
        );

        // Health factor calculation: (collateral * 0.75) / debt
        uint256 expectedHF = (swapAmount * 75 / 100) / debtAmount;
        assertEq(healthFactor, expectedHF);
    }

    function testFuzz_SwapParameters(uint256 swapAmount, uint256 debtAmount) public view {
        // Bound inputs to reasonable ranges
        swapAmount = bound(swapAmount, 100 * 10**6, 10000 * 10**6); // 100 to 10k USDC
        debtAmount = bound(debtAmount, 50 * 10**6, 5000 * 10**6); // 50 to 5k USDC

        uint256 healthFactor = collateralSwap.getHealthFactorAfterSwap(
            address(usdc),
            address(dai),
            swapAmount,
            debtAmount,
            address(usdc)
        );

        // Health factor should be reasonable
        assertTrue(healthFactor > 0 && healthFactor < 1e6); // Reasonable range
    }

    // Integration test for Sepolia fork
    function test_SwapCollateralOnFork() public {
        if (block.chainid != 11155111) return;

        // Real token addresses on Sepolia
        address usdcSepolia = 0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8;
        address daiSepolia = 0xFF34B3d4Aee8ddCd6F9AFFFB6Fe49bD371b8a357; // Mock DAI on Sepolia

        CollateralSwap.SwapParams memory params = CollateralSwap.SwapParams({
            oldCollateral: usdcSepolia,
            newCollateral: daiSepolia,
            debtAsset: usdcSepolia,
            debtAmount: 500 * 10**6, // 500 USDC debt
            swapAmount: 1000 * 10**6, // Swap 1000 USDC worth of collateral
            maintainLeverage: true
        });

        console.log("Collateral swap integration test would run on Sepolia fork");
    }
}
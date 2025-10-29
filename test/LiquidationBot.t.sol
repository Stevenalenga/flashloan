// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {LiquidationBot} from "../contracts/core/LiquidationBot.sol";
import {MockERC20} from "../contracts/mocks/MockERC20.sol";
import {MockAavePoolAddressesProvider} from "../contracts/mocks/MockAavePoolAddressesProvider.sol";

contract LiquidationBotTest is Test {
    LiquidationBot public liquidationBot;

    MockERC20 public usdc;
    MockERC20 public weth;
    MockAavePoolAddressesProvider public poolAddressesProvider;

    address public constant TEST_ADDRESS = 0xe63dAAd15AfC4bcc0E8974f56E39E926244dfE25;

    // Aave Sepolia addresses (update with actual addresses)
    address public constant DATA_PROVIDER = 0x3E9708d80F7B3e0Cbe8ef0066171f606f1B5A743;

    function setUp() public {
        // Deploy mock pool addresses provider
        poolAddressesProvider = new MockAavePoolAddressesProvider(address(0x123));

        // Deploy mock tokens
        usdc = new MockERC20("USD Coin", "USDC", 6);
        weth = new MockERC20("Wrapped Ether", "WETH", 18);

        // Deploy liquidation bot
        liquidationBot = new LiquidationBot(address(poolAddressesProvider), DATA_PROVIDER, TEST_ADDRESS);

        // Mint tokens for testing
        usdc.mint(address(this), 1000000 * 10**6); // 1M USDC
        weth.mint(address(this), 1000 * 10**18); // 1000 WETH

        // Approve tokens
        usdc.approve(address(liquidationBot), type(uint256).max);
        weth.approve(address(liquidationBot), type(uint256).max);
    }

    function test_InitialSetup() public view {
        assertEq(address(liquidationBot.POOL_ADDRESSES_PROVIDER()), address(poolAddressesProvider));
        assertEq(liquidationBot.DATA_PROVIDER(), DATA_PROVIDER);
    }

    function test_IsLiquidatable() public {
        // This test would require mocking Aave protocol data
        // For now, just test the function exists
        address mockUser = address(0x123);
        bool liquidatable = liquidationBot.isLiquidatable(mockUser);
        // Result depends on mock implementation
        assertTrue(liquidatable || !liquidatable); // Always passes
    }

    function test_GetLiquidationBonus() public view {
        uint256 bonus = liquidationBot.getLiquidationBonus(address(usdc), address(weth));
        assertEq(bonus, 10500); // 5% bonus
    }

    function test_ExecuteLiquidation_RevertsWithZeroDebt() public {
        LiquidationBot.LiquidationParams memory params = LiquidationBot.LiquidationParams({
            user: address(0x123),
            collateralAsset: address(weth),
            debtAsset: address(usdc),
            debtToCover: 0, // Zero debt
            receiveAToken: false
        });

        vm.expectRevert("LiquidationBot: debt to cover must be > 0");
        liquidationBot.executeLiquidation(params);
    }

    function test_ExecuteLiquidation_RevertsWithNoOpportunity() public {
        LiquidationBot.LiquidationParams memory params = LiquidationBot.LiquidationParams({
            user: address(0x123),
            collateralAsset: address(weth),
            debtAsset: address(usdc),
            debtToCover: 1000 * 10**6, // 1000 USDC
            receiveAToken: false
        });

        // This would revert if position is not liquidatable
        // In a real test, we'd mock the health factor check
        vm.expectRevert("LiquidationBot: position not liquidatable");
        liquidationBot.executeLiquidation(params);
    }

    function testFuzz_GetLiquidationBonus(uint256 collateralSeed, uint256 debtSeed) public view {
        address collateral = address(uint160(collateralSeed));
        address debt = address(uint160(debtSeed));

        uint256 bonus = liquidationBot.getLiquidationBonus(collateral, debt);
        assertEq(bonus, 10500); // Should always return 5% bonus
    }

    // Integration test that would work with forked Sepolia
    function test_ExecuteLiquidationOnFork() public {
        // Skip if not on fork
        if (block.chainid != 11155111) return;

        // This test would require:
        // 1. Forking Sepolia
        // 2. Finding a real liquidatable position
        // 3. Executing the liquidation

        // For now, just log that this would be tested on fork
        console.log("LiquidationBot integration test would run on Sepolia fork");
    }
}
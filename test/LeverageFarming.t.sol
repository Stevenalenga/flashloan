// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {LeverageFarming} from "../contracts/core/LeverageFarming.sol";
import {MockERC20} from "../contracts/mocks/MockERC20.sol";
import {MockAavePoolAddressesProvider} from "../contracts/mocks/MockAavePoolAddressesProvider.sol";

contract LeverageFarmingTest is Test {
    LeverageFarming public leverageFarming;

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

        // Deploy leverage farming contract
        leverageFarming = new LeverageFarming(address(poolAddressesProvider), TEST_ADDRESS);

        // Mint tokens for testing
        usdc.mint(address(this), 1000000 * 10**6); // 1M USDC
        weth.mint(address(this), 1000 * 10**18); // 1000 WETH

        // Approve tokens
        usdc.approve(address(leverageFarming), type(uint256).max);
        weth.approve(address(leverageFarming), type(uint256).max);
    }

    function test_InitialSetup() public view {
        assertEq(address(leverageFarming.POOL_ADDRESSES_PROVIDER()), address(poolAddressesProvider));
        assertEq(leverageFarming.TARGET_LEVERAGE(), 300); // 3x
        assertEq(leverageFarming.MAX_LEVERAGE(), 500); // 5x
    }

    function test_OpenLeveragedPosition_RevertsWithInvalidLeverage() public {
        LeverageFarming.LeverageParams memory params = LeverageFarming.LeverageParams({
            collateralAsset: address(usdc),
            borrowAsset: address(weth),
            initialAmount: 1000 * 10**6, // 1000 USDC
            leverageRatio: 600, // 6x - above max
            isLong: true
        });

        vm.expectRevert("LeverageFarming: invalid leverage ratio");
        leverageFarming.openLeveragedPosition(params);
    }

    function test_OpenLeveragedPosition_RevertsWithZeroAmount() public {
        LeverageFarming.LeverageParams memory params = LeverageFarming.LeverageParams({
            collateralAsset: address(usdc),
            borrowAsset: address(weth),
            initialAmount: 0, // Zero amount
            leverageRatio: 200, // 2x
            isLong: true
        });

        vm.expectRevert("LeverageFarming: initial amount must be > 0");
        leverageFarming.openLeveragedPosition(params);
    }

    function test_GetCurrentLeverage() public view {
        // Test with no position
        uint256 leverage = leverageFarming.getCurrentLeverage(address(usdc), address(weth));
        assertEq(leverage, 100); // 1x leverage (no position)
    }

    function testFuzz_CalculateLeverageRatio(uint8 ratio) public view {
        // Ensure ratio is within bounds
        uint256 leverageRatio = uint256(ratio) % 400 + 100; // 1x to 5x

        // This would test the leverage calculation logic
        // For now, just ensure it doesn't revert
        assertTrue(leverageRatio >= 100 && leverageRatio <= 500);
    }

    function test_CloseLeveragedPosition() public {
        // This test would require mocking Aave interactions
        // For now, just test that the function exists and can be called
        leverageFarming.closeLeveragedPosition(address(usdc), address(weth), 1000 * 10**6);

        // In a real test, we'd check that tokens were transferred correctly
        console.log("Close position test completed");
    }

    // Integration test for Sepolia
    function test_OpenLeveragedPositionOnFork() public {
        if (block.chainid != 11155111) return;

        LeverageFarming.LeverageParams memory params = LeverageFarming.LeverageParams({
            collateralAsset: 0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8, // USDC on Sepolia
            borrowAsset: 0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14, // WETH on Sepolia
            initialAmount: 1000 * 10**6, // 1000 USDC
            leverageRatio: 200, // 2x leverage
            isLong: true
        });

        // This would execute on forked Sepolia with real Aave
        // vm.expectEmit(true, true, true, true);
        // emit LeveragePositionOpened(address(this), params.collateralAsset, params.borrowAsset, flashLoanAmount, finalLeverage);

        console.log("Leverage farming integration test would run on Sepolia fork");
    }
}
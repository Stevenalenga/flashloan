import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

export default buildModule("FlashLoanModule", (m) => {
  // Get environment variables
  const profitRecipient = m.getParameter("profitRecipient", "0xe63dAAd15AfC4bcc0E8974f56E39E926244dfE25");
  const aavePoolProvider = m.getParameter("aavePoolProvider", "0x0123456789abcDEF0123456789abCDef01234567");
  const aaveDataProvider = m.getParameter("aaveDataProvider", "0x3E9708d80F7B3e0Cbe8ef0066171f606f1B5A743");

  // GMX and Perp addresses (mock for testing, use env vars in production)
  const gmxPositionRouter = m.getParameter("gmxPositionRouter", "0x0000000000000000000000000000000000000123");
  const gmxVault = m.getParameter("gmxVault", "0x0000000000000000000000000000000000000456");
  const perpVault = m.getParameter("perpVault", "0x0000000000000000000000000000000000000789");
  const perpClearingHouse = m.getParameter("perpClearingHouse", "0x0000000000000000000000000000000000000ABC");

  // Deploy mock tokens for testing
  const usdc = m.contract("MockERC20", ["USD Coin", "USDC", 6n]);
  const weth = m.contract("MockERC20", ["Wrapped Ether", "WETH", 18n]);
  const dai = m.contract("MockERC20", ["Dai Stablecoin", "DAI", 18n]);

  // Deploy strategy contracts with configurable profit recipient
  const liquidationBot = m.contract("LiquidationBot", [
    aavePoolProvider,
    aaveDataProvider,
    profitRecipient
  ]);

  const leverageFarming = m.contract("LeverageFarming", [
    aavePoolProvider,
    profitRecipient
  ]);

  const multiProtocolArbitrage = m.contract("MultiProtocolArbitrage", [
    aavePoolProvider,
    profitRecipient
  ]);

  const collateralSwap = m.contract("CollateralSwap", [
    aavePoolProvider,
    profitRecipient
  ]);

  // Perpetual arbitrage with all required addresses
  const perpetualArbitrage = m.contract("PerpetualArbitrage", [
    aavePoolProvider,
    gmxPositionRouter,
    gmxVault,
    perpVault,
    perpClearingHouse,
    profitRecipient
  ]);

  // Mint initial tokens for testing
  m.call(usdc, "mint", [m.getAccount(0), 1000000n * 10n ** 6n]); // 1M USDC
  m.call(weth, "mint", [m.getAccount(0), 1000n * 10n ** 18n]); // 1000 WETH
  m.call(dai, "mint", [m.getAccount(0), 1000000n * 10n ** 18n]); // 1M DAI

  return {
    usdc,
    weth,
    dai,
    liquidationBot,
    leverageFarming,
    multiProtocolArbitrage,
    collateralSwap,
    perpetualArbitrage
  };
});
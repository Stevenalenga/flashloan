# DeFi Flash Loan Strategies

This project implements 5 different DeFi flash loan strategies on Ethereum, built with Hardhat 3 Beta, Foundry for testing, and Viem for Ethereum interactions.

## 🚀 Strategies Implemented

### 1. **LiquidationBot.sol** - Liquidation Arbitrage
- Uses flash loans to liquidate undercollateralized positions on Aave
- Seizes collateral and profits from liquidation bonus
- **Risk**: Position health factor monitoring

### 2. **LeverageFarming.sol** - Leverage Farming/Margin Trading
- Atomically creates leveraged positions using flash loans
- Deposits collateral, borrows assets, swaps for more collateral
- **Risk**: Price slippage, liquidation

### 3. **MultiProtocolArbitrage.sol** - Cross-DEX Arbitrage
- Exploits price differences between DEXes (Uniswap, SushiSwap, etc.)
- Flash loans provide instant liquidity for arbitrage
- **Risk**: MEV, gas costs, slippage

### 4. **PerpetualArbitrage.sol** - Perpetual DEX Arbitrage
- Arbitrages between GMX and Perpetual Protocol funding rates
- Opens opposite positions to profit from rate differences
- **Risk**: Protocol-specific risks, funding rate changes

### 5. **CollateralSwap.sol** - Collateral Position Refinancing
- Swaps collateral types without closing positions
- Maintains leverage while optimizing for better yields
- **Risk**: Price impact during swaps

## 🏗️ Architecture

```
contracts/
├── base/
│   └── FlashLoanBase.sol          # Common flash loan logic
├── core/
│   ├── LiquidationBot.sol         # Liquidation strategy
│   ├── LeverageFarming.sol        # Leverage strategy
│   ├── MultiProtocolArbitrage.sol # DEX arbitrage
│   ├── PerpetualArbitrage.sol     # Perpetual arbitrage
│   └── CollateralSwap.sol         # Collateral swap
├── libraries/
│   ├── DexRouter.sol              # DEX interaction utilities
│   └── SafeMath.sol               # Safe arithmetic
├── interfaces/
│   ├── IAave.sol                  # Aave protocol interfaces
│   ├── IUniswapV3.sol             # Uniswap V3 interfaces
│   └── IPerpetuals.sol            # Perpetual DEX interfaces
└── mocks/
    └── MockERC20.sol              # ERC20 token mock
```

## 🧪 Testing

### Unit Tests
```shell
# Run all tests
npx hardhat test

# Run Solidity tests only
npx hardhat test solidity

# Run TypeScript integration tests
npx hardhat test nodejs
```

### Test Coverage
- **LiquidationBot.t.sol** - Liquidation logic tests
- **LeverageFarming.t.sol** - Leverage position tests
- **MultiProtocolArbitrage.t.sol** - Arbitrage execution tests
- **PerpetualArbitrage.t.sol** - Funding rate arbitrage tests
- **CollateralSwap.t.sol** - Collateral swap tests

## 🚀 Deployment

### Local Development
```bash
# Deploy to local Hardhat network
npx hardhat ignition deploy ignition/modules/FlashLoan.ts
```

### Sepolia Testnet
Set your private key and RPC URL in `.env`, then deploy:
```bash
npx hardhat ignition deploy --network sepolia ignition/modules/FlashLoan.ts \
  --parameters profitRecipient=$PROFIT_RECIPIENT \
  --parameters aavePoolProvider=$AAVE_POOL_ADDRESSES_PROVIDER_SEPOLIA \
  --parameters aaveDataProvider=$AAVE_DATA_PROVIDER_SEPOLIA
```

### Ethereum Mainnet
For production deployment:
```bash
npx hardhat ignition deploy --network mainnet ignition/modules/FlashLoan.ts \
  --parameters profitRecipient=$PROFIT_RECIPIENT \
  --parameters aavePoolProvider=$AAVE_POOL_ADDRESSES_PROVIDER_MAINNET \
  --parameters aaveDataProvider=$AAVE_DATA_PROVIDER_MAINNET
```

### Using Environment Variables in Scripts

Create deployment scripts that read from environment:

```typescript
// scripts/deploy.ts
import { ethers } from "hardhat";

async function main() {
  const profitRecipient = process.env.PROFIT_RECIPIENT!;
  const poolProvider = process.env.AAVE_POOL_ADDRESSES_PROVIDER_SEPOLIA!;

  const LiquidationBot = await ethers.getContractFactory("LiquidationBot");
  const bot = await LiquidationBot.deploy(poolProvider, profitRecipient);

  console.log("LiquidationBot deployed to:", bot.address);
}
```

## 🔧 Configuration

### Environment Variables Setup

**CRITICAL SECURITY NOTICE**: Never commit your `.env` file to version control!

1. **Copy the template**:
   ```bash
   cp .env.example .env
   ```

2. **Fill in your values** in `.env`:
   ```bash
   # Your wallet address where profits will be sent
   PROFIT_RECIPIENT=0xe63dAAd15AfC4bcc0E8974f56E39E926244dfE25

   # Get from Infura/Alchemy
   SEPOLIA_RPC_URL=https://sepolia.infura.io/v3/YOUR_PROJECT_ID
   MAINNET_RPC_URL=https://mainnet.infura.io/v3/YOUR_PROJECT_ID

   # NEVER share these - use hardware wallet or secure key management
   SEPOLIA_PRIVATE_KEY=0xYOUR_PRIVATE_KEY
   MAINNET_PRIVATE_KEY=0xYOUR_PRIVATE_KEY
   ```

### Why Environment Variables?

✅ **Security**: Sensitive data stays local
✅ **Flexibility**: Easy to change addresses without redeploying
✅ **Multi-environment**: Different configs for testnet/mainnet
✅ **Best Practice**: Industry standard for DeFi projects

### Contract Configuration

All contracts now accept a `profitRecipient` address in their constructors, making them:

- **Configurable**: Change profit destination without code changes
- **Upgradeable**: Modify behavior through deployment parameters
- **Secure**: No hardcoded addresses in contract bytecode

## ⚠️ Security Considerations

### Flash Loan Risks
- **Atomicity**: All operations must complete in one transaction
- **Gas Costs**: High gas fees can eat into profits
- **Slippage**: Price movements during execution
- **MEV**: Front-running by other bots
- **Protocol Limits**: Flash loan size restrictions

### Mitigation Strategies
- Slippage protection with minimum output amounts
- Gas estimation before execution
- Emergency pause mechanisms
- Access controls for administrative functions

## 📊 Performance

### Gas Costs (Estimated)
- **LiquidationBot**: ~200k-300k gas
- **LeverageFarming**: ~400k-600k gas
- **MultiProtocolArbitrage**: ~300k-500k gas
- **PerpetualArbitrage**: ~500k-800k gas
- **CollateralSwap**: ~350k-550k gas

### Profitability Thresholds
- Minimum profit: 0.01 ETH (~$20 at $2000/ETH)
- Flash loan fee: 0.09% (Aave V3)
- Recommended minimum profit: 0.05 ETH after fees

## 🔗 Protocol Integrations

### Lending Protocols
- **Aave V3**: Primary lending protocol for flash loans and positions

### DEX Protocols
- **Uniswap V3**: Primary DEX for swaps and arbitrage
- **GMX**: Perpetual futures for arbitrage
- **Perpetual Protocol**: Additional perpetual DEX

### Token Support
- **USDC**: Primary stablecoin for flash loans
- **WETH**: Primary volatile asset
- **DAI**: Alternative stablecoin

## 🛠️ Development

### Prerequisites
- Node.js 18+
- Foundry (for Solidity testing)
- Hardhat 3 Beta

### Installation
```shell
npm install
forge install
```

### Compilation
```shell
npx hardhat compile
```

### Testing
```shell
# Unit tests
forge test

# Integration tests
npx hardhat test
```

## 📈 Monitoring & Analytics

### Key Metrics
- Success rate of flash loan executions
- Average profit per transaction
- Gas cost efficiency
- Slippage impact

### Alerts
- Failed transactions
- Low profitability
- High gas prices
- Protocol parameter changes

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## 📜 License

UNLICENSED - See individual contract licenses

## ⚖️ Disclaimer

This code is for educational and research purposes. Flash loan strategies carry significant financial risk. Always test thoroughly on testnets before mainnet deployment. The authors are not responsible for any financial losses incurred through the use of this code.

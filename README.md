# Decentralized Learning Rewards

A decentralized platform that incentivizes education and skill development through blockchain-based rewards and peer-to-peer tutoring marketplace.

## 🎯 Project Overview

This platform leverages the Stacks blockchain to create a comprehensive ecosystem for learning rewards, featuring:
- **NFT-based Educational Credentials**: Verifiable, transferable proof of skills and achievements
- **Peer-to-Peer Tutoring Marketplace**: Direct connections between learners and educators with STX-based payments
- **Decentralized Reward Distribution**: Transparent, automated reward systems for learning milestones

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Frontend Application                     │
├─────────────────────────────────────────────────────────────┤
│                    Stacks.js Integration                   │
├─────────────────────────────────────────────────────────────┤
│            Smart Contracts (Clarity Language)              │
│  ┌─────────────────────┐  ┌─────────────────────────────┐  │
│  │  Skill Credential   │  │  Peer Tutoring Marketplace │  │
│  │       NFT           │  │                             │  │
│  └─────────────────────┘  └─────────────────────────────┘  │
├─────────────────────────────────────────────────────────────┤
│                     Stacks Blockchain                      │
└─────────────────────────────────────────────────────────────┘
```

## 📋 Smart Contracts

### 1. Skill Credential NFT (`skill-credential-nft.clar`)
- **Purpose**: Issues NFT-based credentials for completed courses and skill validations
- **Features**:
  - SIP009 compliant NFT implementation
  - Metadata management for skill descriptions and achievement levels
  - Administrative controls for credential minting and validation
  - Transfer restrictions and authenticity verification

### 2. Peer Tutoring Marketplace (`peer-tutoring-marketplace.clar`)
- **Purpose**: Facilitates peer-to-peer tutoring sessions with escrow functionality
- **Features**:
  - Tutor registration and skill listing
  - Session booking and scheduling
  - STX-based payment escrow system
  - Dispute resolution mechanism
  - Automatic payment release upon completion

## 🚀 Development Setup

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) >= 1.0.0
- [Node.js](https://nodejs.org/) >= 16.0.0
- [Stacks CLI](https://docs.stacks.co/docs/cli)

### Installation

```bash
# Clone the repository
git clone https://github.com/christianajoy789/decentralized-learning-rewards.git
cd decentralized-learning-rewards

# Install dependencies
npm install

# Run Clarinet checks
clarinet check

# Run tests
clarinet test
```

### Local Development

```bash
# Start local blockchain
clarinet integrate

# Deploy contracts to local testnet
clarinet deploy --local

# Run frontend development server
npm run dev
```

## 🧪 Testing

### Unit Tests
```bash
# Run all contract tests
clarinet test

# Run specific test file
clarinet test tests/skill-credential-nft_test.ts

# Run with coverage
clarinet test --coverage
```

### Integration Tests
```bash
# Run integration tests with local blockchain
npm run test:integration

# Run end-to-end tests
npm run test:e2e
```

## 📖 Usage Examples

### Minting Educational Credentials
```clarity
;; Mint a skill credential NFT
(contract-call? .skill-credential-nft mint-credential 
  "Blockchain Development" 
  "Advanced Clarity Programming" 
  u42 
  'SP1234...)
```

### Creating Tutoring Sessions
```clarity
;; Register as tutor and create session
(contract-call? .peer-tutoring-marketplace create-tutoring-session
  "Smart Contract Development"
  u1000000  ;; 1 STX in microSTX
  u60)      ;; 60 minutes
```

## 🔧 Configuration

### Environment Variables
```bash
STACKS_NETWORK=testnet
CONTRACT_ADDRESS=ST1234...
ADMIN_PRIVATE_KEY=your_private_key_here
```

### Deployment Configuration
```toml
[network]
name = "testnet"
node_rpc_address = "https://stacks-node-api.testnet.stacks.co"
```

## 🚢 Deployment

### Testnet Deployment
```bash
# Deploy to Stacks testnet
clarinet deploy --testnet

# Verify deployment
stacks-cli contract-status --contract-address=ST...
```

### Mainnet Deployment
```bash
# Deploy to Stacks mainnet
clarinet deploy --mainnet

# Monitor deployment
stacks-cli transaction-status --tx-id=0x...
```

## 🔒 Security Considerations

- **Access Control**: Administrative functions are restricted to contract owner
- **Input Validation**: All user inputs are validated and sanitized
- **Overflow Protection**: Safe arithmetic operations prevent integer overflow
- **State Consistency**: Atomic operations ensure consistent contract state

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

### Development Guidelines
- Follow Clarity best practices
- Write comprehensive tests for new features
- Update documentation for API changes
- Ensure all tests pass before submitting PR

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

- Stacks Foundation for blockchain infrastructure
- Clarity language development team
- Open source contributors and community

## 📞 Support

- 📧 Email: christianajoy789@gmail.com
- 🐛 Issues: [GitHub Issues](https://github.com/christianajoy789/decentralized-learning-rewards/issues)
- 💬 Discord: [Stacks Community](https://discord.gg/stacks)

## 🗺️ Roadmap

- [ ] Mobile application development
- [ ] Multi-language support for credentials
- [ ] Advanced reputation scoring system
- [ ] Integration with traditional education platforms
- [ ] Cross-chain compatibility

---

Built with ❤️ on Stacks blockchain
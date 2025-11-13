# Grid-Interactive Water Heater Payments

A blockchain-based pay-for-performance system for thermal storage and frequency response using smart contracts on the Stacks blockchain.

## Overview

This project implements a decentralized payment infrastructure for grid-interactive water heaters that provide thermal energy storage and frequency response services. The system enables transparent, automated compensation for distributed energy resources participating in grid stabilization.

## Problem Statement

Grid-interactive water heaters can serve as valuable distributed energy resources by:
- Storing thermal energy during off-peak hours
- Providing fast frequency response to grid signals
- Reducing peak demand on the electrical grid

However, traditional payment systems for these services are:
- Centralized and opaque
- Slow to process performance-based payments
- Lack real-time verification of response quality

## Solution

Our smart contract system provides:
1. **Real-time Telemetry Integration** - Gateway for CTA-2045/OCF protocols to capture setpoint and state data
2. **Automated Response Verification** - Fast and slow response scoring against grid signals
3. **Transparent Payment Distribution** - Monthly capacity and performance-based payments with automatic clawbacks for non-compliance

## Architecture

### Contracts

#### telemetry-adapter
CTA-2045/OCF gateway that captures and validates real-time device telemetry including:
- Current setpoint values
- Device state (heating, idle, standby)
- Temperature readings
- Energy consumption metrics

#### response-verifier
Scoring engine that evaluates device performance against grid signals:
- Fast frequency response (sub-second)
- Slow frequency response (minutes)
- Compliance scoring
- Performance metrics calculation

#### payout-schedule
Payment distribution system that handles:
- Monthly capacity payments based on enrollment
- Performance-based incentives
- Automatic clawbacks for underperformance
- Payment history tracking

## Key Features

- **Decentralized Verification**: All telemetry and performance data verified on-chain
- **Transparent Payments**: Payment calculations visible and auditable
- **Automated Enforcement**: Smart contracts automatically enforce payment rules
- **Performance-Based**: Rewards tied directly to measured grid response quality
- **No Trust Required**: Cryptographic proofs eliminate need for trusted intermediaries

## Use Cases

1. **Utility Programs**: Utilities can offer performance-based incentives for water heater grid services
2. **Aggregators**: Third-party aggregators can manage fleets of devices with transparent settlement
3. **Device Owners**: Homeowners receive automated payments for providing grid services
4. **Grid Operators**: Real-time visibility into distributed thermal storage capacity

## Technology Stack

- **Blockchain**: Stacks (Bitcoin Layer 2)
- **Smart Contract Language**: Clarity
- **Protocols**: CTA-2045, OCF (Open Connectivity Foundation)
- **Development Framework**: Clarinet

## Getting Started

### Prerequisites

- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/miliky419a-del/Grid-Interactive-Water-Heater-Payments.git
cd Grid-Interactive-Water-Heater-Payments

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Contract Deployment

```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Interactions

### Register Device
```clarity
(contract-call? .telemetry-adapter register-device device-id owner)
```

### Submit Telemetry
```clarity
(contract-call? .telemetry-adapter submit-telemetry device-id temperature setpoint state)
```

### Score Response
```clarity
(contract-call? .response-verifier score-response device-id signal-id actual-response expected-response)
```

### Distribute Payment
```clarity
(contract-call? .payout-schedule distribute-payment device-id performance-score)
```

## Payment Model

### Capacity Payments
- Fixed monthly payment for enrolled devices
- Based on rated capacity and availability commitment

### Performance Payments
- Variable payment based on response quality
- Scored on accuracy, speed, and reliability
- Calculated monthly based on cumulative performance

### Clawbacks
- Automatic deductions for missed events
- Proportional to severity of non-compliance
- Enforced transparently via smart contract logic

## Security Considerations

- Device authentication via cryptographic signatures
- Owner-only telemetry submission
- Admin-controlled payment distribution
- Immutable performance records

## Roadmap

- [x] Core smart contract development
- [ ] Integration with CTA-2045 devices
- [ ] Web dashboard for monitoring
- [ ] Mobile app for device owners
- [ ] Multi-device aggregation support
- [ ] Cross-chain payment settlements

## Contributing

Contributions welcome! Please read our contributing guidelines before submitting PRs.

## License

MIT License - see LICENSE file for details

## Contact

For questions or support, please open an issue on GitHub.

## Acknowledgments

Built on Stacks blockchain infrastructure and inspired by grid modernization initiatives worldwide.

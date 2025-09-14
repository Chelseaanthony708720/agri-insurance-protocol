# Agricultural Insurance Protocol 🌾

## Overview
A decentralized weather-based crop insurance system built on Stacks blockchain using Clarity smart contracts. This protocol automates crop insurance claims based on weather data, providing farmers with reliable and transparent protection against weather-related crop losses.

## Features
- **Weather-Based Claims**: Automated payouts based on predefined weather conditions
- **Policy Management**: Create, update, and manage insurance policies
- **Premium Calculation**: Dynamic premium pricing based on risk assessment
- **Claims Processing**: Transparent and automated claims settlement
- **Multi-Crop Support**: Insurance coverage for various crop types

## Smart Contracts

### 1. Policy Manager Contract
Handles the creation, management, and lifecycle of insurance policies including:
- Policy registration and activation
- Premium collection and management
- Policy holder verification
- Coverage area and crop type tracking

### 2. Claims Processor Contract  
Manages the claims submission and processing workflow including:
- Weather data validation
- Automated claim assessment
- Payout calculations and distribution
- Claims history tracking

## Core Functionality

### Policy Creation
Farmers can create insurance policies by:
1. Registering their farm details and crop information
2. Selecting coverage parameters (crop type, area, coverage amount)
3. Paying the calculated premium
4. Activating the policy for the growing season

### Claims Processing
When adverse weather conditions occur:
1. Weather data is submitted to the claims processor
2. The system verifies if conditions trigger coverage
3. Claims are automatically processed if thresholds are met
4. Payouts are distributed to affected policy holders

### Risk Assessment
The system calculates premiums based on:
- Historical weather patterns for the region
- Crop type vulnerability factors
- Coverage amount and duration
- Regional risk multipliers

## Technical Architecture

### Data Structures
- **Policy**: Contains farmer details, crop info, coverage terms, and status
- **Claim**: Tracks claim submission, weather data, and payout information
- **Weather Event**: Records meteorological data for claim validation

### Key Functions
- `create-policy`: Register new insurance policy
- `pay-premium`: Process premium payments
- `submit-claim`: File insurance claim
- `process-claim`: Automated claim assessment
- `distribute-payout`: Transfer compensation to farmers

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Node.js](https://nodejs.org/) - For testing and development tools

### Installation
```bash
# Clone the repository
git clone <repository-url>
cd agri-insurance-protocol

# Install dependencies
npm install

# Run tests
npm test

# Check contract syntax
clarinet check
```

### Testing
The project includes comprehensive tests for:
- Policy creation and management
- Claims processing logic
- Weather data validation
- Payout calculations
- Error handling scenarios

### Deployment
Deploy contracts to Stacks blockchain:
```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Usage Examples

### Creating a Policy
```clarity
(contract-call? .policy-manager create-policy 
  {
    farmer-id: tx-sender,
    crop-type: u1,  ; 1 = corn, 2 = wheat, etc.
    coverage-area: u100,  ; in acres
    coverage-amount: u50000,  ; in microSTX
    premium-amount: u5000
  }
)
```

### Filing a Claim
```clarity
(contract-call? .claims-processor submit-claim
  {
    policy-id: u1,
    weather-event-type: u1,  ; drought
    loss-percentage: u80,
    evidence-hash: 0x123...
  }
)
```

## Security Features
- Multi-signature requirements for large payouts
- Time-locked claims to prevent fraud
- Weather data verification from multiple sources
- Premium escrow for policy holder protection

## Governance
The protocol includes governance mechanisms for:
- Updating risk assessment parameters
- Adding new crop types and coverage options
- Adjusting weather threshold triggers
- Protocol fee management

## Contributing
We welcome contributions! Please see our contributing guidelines for details on:
- Code style and standards
- Testing requirements
- Pull request process
- Issue reporting

## License
This project is licensed under the MIT License - see the LICENSE file for details.

## Support
For questions and support:
- GitHub Issues for bug reports and feature requests
- Community Discord for discussions
- Documentation Wiki for detailed guides

## Roadmap
- [ ] Multi-oracle weather data integration
- [ ] Mobile app for farmers
- [ ] Integration with agricultural IoT devices
- [ ] Parametric insurance for livestock
- [ ] Cross-chain compatibility

---

*Built with ❤️ for farmers worldwide*

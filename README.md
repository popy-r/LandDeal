# LandDeal

LandDeal is a secure escrow system smart contract for raw land purchase transactions on the Stacks blockchain. The contract protects both buyers and sellers by holding funds in escrow until all conditions are met, providing a trustless transaction environment for real estate deals.

## Features

- **Secure Escrow System**: Holds buyer funds safely until deal completion
- **Multi-Party Approval**: Requires both buyer and seller approval to complete transactions
- **Dispute Resolution**: Built-in arbitration system for handling conflicts
- **Automated Refunds**: Automatic fund return for expired or cancelled deals
- **Configurable Terms**: Flexible deposit and closing deadlines
- **Fee Structure**: Transparent contract fee system (default 2.5%)
- **Deal Tracking**: Comprehensive deal status monitoring and history

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity v2
- **Epoch**: 2.5
- **Contract Version**: 1.0.0
- **Fee Structure**: 2.5% (250 basis points) - configurable by contract owner
- **Maximum Fee**: 10% (1000 basis points)

## Deal Status Types

- `PENDING (0)`: Deal created, awaiting escrow deposit
- `FUNDED (1)`: Escrow deposited, awaiting approvals
- `COMPLETED (2)`: Deal successfully completed
- `CANCELLED (3)`: Deal cancelled or expired
- `DISPUTED (4)`: Deal under arbitration

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) for local development
- [Node.js](https://nodejs.org/) (v16 or higher)
- [Stacks CLI](https://docs.stacks.co/docs/command-line-interface)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd LandDeal
```

2. Install dependencies:
```bash
cd LandDeal_contract
npm install
```

3. Initialize Clarinet (if not already done):
```bash
clarinet new .
```

## Usage Examples

### Creating a New Deal

```clarity
;; Create a land deal with escrow protection
(contract-call? .LandDeal create-deal
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; seller
  'SP1WTA0YBPC5R6GDMPPJCEDEA6Z2ZEPNMQ4C39W6M   ;; buyer
  "Prime 5-acre lot in Colorado Mountains, Lot #123, Clear Creek County"
  u100000000000  ;; purchase price (100,000 STX)
  u10000000000   ;; escrow amount (10,000 STX)
  u1000          ;; deposit deadline (block height)
  u2000          ;; closing deadline (block height)
  (some 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE)  ;; arbitrator
)
```

### Depositing Escrow Funds

```clarity
;; Buyer deposits escrow funds for deal ID 1
(contract-call? .LandDeal deposit-escrow u1)
```

### Approving Deal Completion

```clarity
;; Both buyer and seller must approve
(contract-call? .LandDeal approve-completion u1)
```

### Cancelling a Deal

```clarity
;; Cancel deal if conditions allow
(contract-call? .LandDeal cancel-deal u1)
```

## Contract Functions Documentation

### Public Functions

#### `create-deal`
Creates a new land purchase deal with escrow protection.

**Parameters:**
- `seller`: Principal address of the land seller
- `buyer`: Principal address of the land buyer
- `land-description`: String description of the property (max 500 chars)
- `purchase-price`: Total purchase price in microSTX
- `escrow-amount`: Escrow deposit amount in microSTX
- `deposit-deadline`: Block height deadline for escrow deposit
- `closing-deadline`: Block height deadline for deal completion
- `arbitrator`: Optional arbitrator principal for dispute resolution

**Returns:** `(ok deal-id)` on success

#### `deposit-escrow`
Allows buyer to deposit escrow funds for a specific deal.

**Parameters:**
- `deal-id`: Unique identifier of the deal

**Returns:** `(ok true)` on success

#### `approve-completion`
Allows deal participants to approve transaction completion.

**Parameters:**
- `deal-id`: Unique identifier of the deal

**Returns:** `(ok true)` on success

#### `cancel-deal`
Cancels a deal and returns funds if applicable.

**Parameters:**
- `deal-id`: Unique identifier of the deal

**Returns:** `(ok true)` on success

#### `initiate-dispute`
Initiates dispute resolution process for a funded deal.

**Parameters:**
- `deal-id`: Unique identifier of the deal

**Returns:** `(ok true)` on success

#### `resolve-dispute`
Resolves a disputed deal (arbitrator or contract owner only).

**Parameters:**
- `deal-id`: Unique identifier of the deal
- `award-to-seller`: Boolean indicating fund recipient

**Returns:** `(ok true)` on success

#### `set-contract-fee-rate`
Updates the contract fee rate (contract owner only).

**Parameters:**
- `new-rate`: New fee rate in basis points (max 1000 = 10%)

**Returns:** `(ok true)` on success

### Read-Only Functions

#### `get-deal`
Retrieves complete deal information.

**Parameters:**
- `deal-id`: Unique identifier of the deal

**Returns:** Deal data map or `none`

#### `get-deal-funds`
Retrieves escrow fund information for a deal.

**Parameters:**
- `deal-id`: Unique identifier of the deal

**Returns:** Funds data map or `none`

#### `get-next-deal-id`
Returns the next available deal ID.

**Returns:** `uint` next deal ID

#### `get-contract-fee-rate`
Returns current contract fee rate.

**Returns:** `uint` fee rate in basis points

#### `is-deal-expired`
Checks if a deal has expired based on deposit deadline.

**Parameters:**
- `deal-id`: Unique identifier of the deal

**Returns:** `bool` expiration status

## Deployment Guide

### Local Testing

1. Run contract tests:
```bash
npm test
```

2. Run tests with coverage:
```bash
npm run test:report
```

3. Watch mode for development:
```bash
npm run test:watch
```

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`
2. Deploy using Clarinet:
```bash
clarinet publish --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`
2. Deploy using Clarinet:
```bash
clarinet publish --mainnet
```

## Security Notes

### Smart Contract Security

- **Reentrancy Protection**: Contract uses secure patterns to prevent reentrancy attacks
- **Access Control**: Strict participant validation for all deal operations
- **Fund Safety**: Escrow funds are held securely and can only be released through proper channels
- **Deadline Enforcement**: Automatic expiration handling prevents indefinite fund locks
- **Arbitration System**: Built-in dispute resolution mechanism for conflict handling

### Best Practices

1. **Verify Participants**: Always verify seller and buyer addresses before creating deals
2. **Set Reasonable Deadlines**: Ensure adequate time for deposit and closing deadlines
3. **Use Arbitrators**: Consider appointing trusted arbitrators for high-value transactions
4. **Monitor Deal Status**: Regularly check deal status and take action before deadlines
5. **Understand Fees**: Factor in contract fees (2.5% default) when planning transactions

### Error Codes

- `u100`: Unauthorized access
- `u101`: Deal not found
- `u102`: Deal already exists
- `u103`: Insufficient payment
- `u104`: Deal not in correct status
- `u105`: Deal expired
- `u106`: Invalid participant
- `u107`: Funds already deposited
- `u108`: No funds to withdraw

## Contract Architecture

The LandDeal contract consists of:

- **Data Maps**: Store deal information and fund tracking
- **Constants**: Define error codes and status types
- **Private Functions**: Internal utility functions for validation
- **Public Functions**: External interfaces for deal management
- **Read-Only Functions**: Query functions for deal information

## License

This project is licensed under the ISC License.

## Contributing

Contributions are welcome! Please ensure all tests pass and follow the existing code style.

## Support

For issues and questions, please create an issue in the project repository.
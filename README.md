# STX Subscription Payment System

A decentralized subscription-based payment system built on Stacks blockchain using STX tokens. Designed for content creators, newsletter publishers, streaming services, and other recurring payment use cases.

## Overview

This smart contract enables creators to offer subscription-based services with automatic STX payments from subscribers. The system handles recurring billing, subscription management, and creator payouts in a trustless manner.

## User Roles

- **Creator (Merchant)**: Offers recurring content or services, sets subscription plans, receives payments
- **Subscriber (Customer)**: Pays periodically for access to creator's content or services

## Core Features

### 🔄 Recurring Billing
- Automated STX payments based on subscription intervals
- Support for multiple billing cycles (weekly, monthly, quarterly, yearly)
- Flexible pricing per subscription plan

### 📋 Subscription Management
- Create custom subscription plans with price and duration
- Start/pause/cancel subscriptions
- Track subscription status and payment history

### 💰 Payment Processing
- Direct STX transfers from subscribers to creators
- Manual renewal system (user-triggered due to Clarity limitations)
- Secure escrow and payout mechanisms

### ⚡ Auto-Renewal Simulation
- Manual subscription renewal calls (no cron jobs in Clarity)
- Grace period handling for failed renewals
- Subscription expiration management

## Technical Constraints

- **Manual Execution**: Smart contracts cannot auto-execute on timers - users must call renewal functions
- **No Cron Jobs**: Clarity doesn't support automated scheduled tasks
- **Storage Optimization**: Only tracks active subscriptions to minimize blockchain storage
- **Gas Efficiency**: Optimized for minimal transaction costs

## Contract Functions

### Public Functions
- `create-subscription-plan`: Creator sets up new subscription offering
- `subscribe`: User subscribes to a creator's plan
- `renew-subscription`: Manual subscription renewal
- `cancel-subscription`: Cancel active subscription
- `withdraw-earnings`: Creator withdraws accumulated payments

### Read-Only Functions
- `get-subscription-info`: Check subscription status and details
- `get-creator-earnings`: View creator's pending earnings
- `is-subscription-active`: Verify subscription validity

## Getting Started

### Prerequisites
- [Clarinet](https://docs.hiro.so/stacks/clarinet) installed
- Node.js for running tests
- STX tokens for transactions

### Installation

```bash
# Clone the repository
git clone <repository-url>
cd subscription_payment

# Install dependencies
npm install

# Run tests
npm test

# Deploy to testnet
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

## Test Suite

The project includes a comprehensive test suite built with Vitest and Stacks testing framework, covering all contract functionality with 900+ lines of test code.

### Test Coverage

#### Core Contract Functions
- **Contract Initialization**: Verifies default values and platform statistics
- **Plan Creation**: Tests plan creation, validation, and creator earnings initialization
- **Subscription Management**: Covers subscription creation, duplicate prevention, and STX transfers
- **Subscription Renewal**: Tests renewal functionality and authorization
- **Subscription Cancellation**: Verifies cancellation logic and status updates
- **Creator Earnings**: Tests earning calculations, withdrawals, and balance updates
- **Plan Management**: Covers plan updates and authorization checks

#### Administrative Functions
- **Contract Pausing**: Tests owner-only pause/unpause functionality
- **Platform Fee Management**: Verifies fee withdrawal and owner authorization
- **Access Control**: Ensures proper authorization for admin functions

#### Read-Only Functions
- **Data Retrieval**: Tests all getter functions for plans, subscriptions, and earnings
- **Status Checks**: Verifies subscription activity and expiration logic
- **Platform Statistics**: Tests revenue tracking and subscription counts

#### Edge Cases & Security
- **Subscription Expiration**: Tests time-based subscription expiration
- **Contract Pause Protection**: Ensures operations are blocked when paused
- **Multiple Subscriptions**: Tests concurrent subscription management
- **Fee Calculations**: Verifies correct platform fee distribution (2.5%)
- **Input Validation**: Tests error handling for invalid parameters

### Test Structure

```typescript
describe("Sub-Pay Smart Contract Tests", () => {
  // Contract initialization tests
  // Plan creation and management tests
  // Subscription lifecycle tests
  // Financial operations tests
  // Security and edge case tests
});
```

### Running Tests

```bash
# Run all tests
npm test

# Run tests with coverage
npm run test:coverage

# Run specific test suite
npm test -- --grep "Subscription Management"
```

### Test Accounts

The test suite uses multiple simulated accounts:
- **Deployer**: Contract owner and admin
- **Creator1/Creator2**: Content creators offering subscription plans
- **Subscriber1/Subscriber2**: Users subscribing to plans
- **User1**: General user for read-only function testing

### Usage Example

```clarity
;; Creator creates a monthly plan for 100 STX
(contract-call? .sub-pay create-subscription-plan u100 u2592000) ;; 30 days in seconds

;; User subscribes to plan
(contract-call? .sub-pay subscribe tx-sender plan-id)

;; Renew subscription (called by user)
(contract-call? .sub-pay renew-subscription subscription-id)
```

## Architecture

The system uses efficient data structures to track:
- Subscription plans and pricing
- Active subscriber relationships
- Payment schedules and history
- Creator earnings and withdrawals

## Limitations

- Manual renewal required (no automatic recurring payments)
- Users responsible for timely subscription renewals
- No built-in notification system for expiring subscriptions

## License

MIT License

## Contributing

1. Fork the repository
2. Create your feature branch
3. Add comprehensive tests
4. Submit a pull request

---

*Built with ❤️ on Stacks blockchain*


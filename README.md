# Yield Farming Protocol

A production-ready, secure, and fully-tested Yield Farming smart contract protocol built with Solidity and Foundry. It allows users to stake ERC-20 tokens to earn reward tokens over time, featuring advanced DeFi mechanics such as deflationary fees and emergency safety controls.

## 🚀 Key Features

- **Multi-Pool Support**: The protocol owner can create and manage multiple yield farming pools, each with its own specific staking token and reward rate.
- **Configurable Deflationary Fees**: Supports an optional fee system on deposits. A percentage of the staked amount can be routed to a protocol Treasury, while another percentage is sent to a `dEaD` address (burned), making the staking token deflationary. Fees are capped at a maximum of 10% to protect users.
- **Emergency Controls**:
  - **Pausable**: The protocol can be paused by the owner in case of an unforeseen vulnerability, halting all regular deposits and withdrawals.
  - **Emergency Withdraw**: Users can ALWAYS retrieve their staked funds using `emergencyWithdraw`, even if the contract is paused or the reward logic fails. This guarantees that user funds are never locked.
- **Gas Optimized & Secure**: Uses `SafeERC20` for token transfers and `ReentrancyGuard` to protect all state-changing functions against reentrancy attacks.
- **100% Test Coverage**: The smart contracts have been thoroughly tested using Foundry, achieving a 100% coverage score across lines, statements, branches, and functions.

## ⚙️ How it Works

1. **Pool Creation**: The `owner` creates a pool for a specific `stakingToken` and defines a `rewardRate` (tokens distributed per second).
2. **Staking**: Users deposit their `stakingToken` into the pool. If fees are enabled, the treasury and burn fees are deducted automatically, and the net amount is staked.
3. **Accruing Rewards**: Over time, pending rewards accumulate based on the user's share of the total staked amount and the pool's reward rate.
4. **Claiming & Withdrawing**: Users can harvest their rewards at any time or withdraw their initial deposit alongside their accrued rewards.

## 🛠️ Prerequisites

This project is built using [Foundry](https://book.getfoundry.sh/). Make sure you have it installed on your machine.

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
```

## 📦 Installation & Setup

Clone the repository and install the dependencies:

```bash
# Install dependencies (OpenZeppelin Contracts, Forge Std)
forge install
```

Compile the smart contracts:

```bash
forge build
```

## 🧪 Testing

The test suite covers all edge cases, access controls, math calculations, and state transitions. 

To run the tests:

```bash
forge test
```

To view the detailed coverage report:

```bash
forge coverage
```

## 📄 License

This project is licensed under the MIT License.

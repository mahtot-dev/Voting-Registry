# Token-Curated Registry (TCR) Smart Contract

## Overview

This is a comprehensive Token-Curated Registry (TCR) smart contract implementation written in Clarity for the Stacks blockchain. A TCR is a decentralized system that maintains a list of items (entries) where token holders can propose new entries, challenge existing ones, and vote on the outcome of challenges.

## Features

- **Listing Application**: Users can apply to add items to the registry by providing a deposit
- **Challenge System**: Token holders can challenge listed items with economic incentives
- **Commit-Reveal Voting**: Secure voting mechanism that prevents vote manipulation
- **Economic Incentives**: Winners receive rewards from the losing party's deposit
- **Automatic Resolution**: Challenges are resolved based on majority token-weighted votes

## Contract Parameters

- **Minimum Deposit**: 1,000,000 microSTX (1 STX)
- **Challenge Period**: 144 blocks (~24 hours)
- **Commit Period**: 72 blocks (~12 hours)
- **Reveal Period**: 72 blocks (~12 hours)

## Data Structures

### Listing Status
- `STATUS_APPLIED` (0): Initial application state
- `STATUS_LISTED` (1): Successfully listed and whitelisted
- `STATUS_CHALLENGED` (2): Currently under challenge
- `STATUS_REJECTED` (3): Challenge succeeded, item rejected

### Vote Choices
- `VOTE_SUPPORT` (1): Vote to support the listing
- `VOTE_REJECT` (2): Vote to reject the listing

## Core Functions

### Application Functions

#### `apply(data-hash, deposit)`
Submit a new listing application to the registry.

**Parameters:**
- `data-hash`: 32-byte hash representing the listing data
- `deposit`: Amount of tokens to stake (minimum 1 STX)

**Returns:** Listing ID if successful

#### `initialize-balance(amount)`
Initialize token balance for testing purposes.

**Parameters:**
- `amount`: Number of tokens to allocate (max 10,000)

### Challenge Functions

#### `challenge(listing-id, deposit)`
Challenge an existing listing.

**Parameters:**
- `listing-id`: ID of the listing to challenge
- `deposit`: Amount of tokens to stake as challenger

**Returns:** Challenge ID if successful

#### `resolve-challenge(challenge-id)`
Resolve a completed challenge and update listing status.

**Parameters:**
- `challenge-id`: ID of the challenge to resolve

**Returns:** Boolean indicating if challenge succeeded

### Voting Functions

#### `commit-vote(challenge-id, commit-hash, num-tokens)`
Submit a commit during the commit phase of voting.

**Parameters:**
- `challenge-id`: ID of the challenge
- `commit-hash`: Keccak256 hash of (choice + salt + voter)
- `num-tokens`: Number of tokens to stake on this vote

#### `reveal-vote(challenge-id, choice, salt)`
Reveal your vote during the reveal phase.

**Parameters:**
- `challenge-id`: ID of the challenge
- `choice`: Vote choice (1 for support, 2 for reject)
- `salt`: Random number used in commit hash

### Reward Functions

#### `claim-reward(challenge-id)`
Claim voting rewards for winning voters.

**Parameters:**
- `challenge-id`: ID of the resolved challenge

**Returns:** Amount of reward claimed

#### `withdraw(challenge-id)`
Withdraw tokens from unrevealed commits after challenge resolution.

**Parameters:**
- `challenge-id`: ID of the resolved challenge

**Returns:** Amount of tokens withdrawn

## Read-Only Functions

### `get-listing(listing-id)`
Retrieve listing details including applicant, deposit, status, and whitelist status.

### `get-challenge(challenge-id)`
Retrieve challenge details including challenger, reward pool, voting periods, and vote counts.

### `is-whitelisted(listing-id)`
Check if a listing is currently whitelisted in the registry.

### `get-balance(user)`
Get the token balance of a specific user.

### `get-contract-info()`
Get contract parameters and current state information.

## Usage Flow

### 1. Applying for a Listing
```clarity
;; Initialize tokens first (for testing)
(contract-call? .tcr initialize-balance u5000000)

;; Apply for listing with data hash and deposit
(contract-call? .tcr apply 0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef u1000000)
```

### 2. Challenging a Listing
```clarity
;; Challenge listing ID 1 with minimum deposit
(contract-call? .tcr challenge u1 u1000000)
```

### 3. Voting on a Challenge
```clarity
;; Commit phase: Create hash of choice(1) + salt(123) + voter
;; Then commit the vote
(contract-call? .tcr commit-vote u1 0xabcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890 u2000000)

;; Reveal phase: Reveal the actual vote
(contract-call? .tcr reveal-vote u1 u1 u123)
```

### 4. Resolving and Claiming Rewards
```clarity
;; Resolve the challenge after reveal period ends
(contract-call? .tcr resolve-challenge u1)

;; Claim rewards if you voted with the majority
(contract-call? .tcr claim-reward u1)
```

## Error Codes

- `ERR_UNAUTHORIZED` (100): Caller not authorized for action
- `ERR_ALREADY_EXISTS` (101): Resource already exists
- `ERR_NOT_FOUND` (102): Resource not found
- `ERR_INSUFFICIENT_BALANCE` (103): Insufficient token balance
- `ERR_INVALID_AMOUNT` (104): Invalid amount specified
- `ERR_CHALLENGE_EXPIRED` (105): Challenge voting period expired
- `ERR_CHALLENGE_NOT_EXPIRED` (106): Challenge voting period still active
- `ERR_ALREADY_VOTED` (107): User already voted on this challenge
- `ERR_INVALID_VOTE` (108): Invalid vote choice
- `ERR_REVEAL_PERIOD_ACTIVE` (109): Still in commit period
- `ERR_COMMIT_PERIOD_EXPIRED` (110): Commit period has ended
- `ERR_INVALID_REVEAL` (111): Reveal doesn't match commit
- `ERR_ALREADY_REVEALED` (112): Vote already revealed
- `ERR_NOT_CHALLENGED` (113): Listing not under challenge
- `ERR_INVALID_STATUS` (114): Invalid listing status for operation
- `ERR_INVALID_INPUT` (115): Invalid input parameters

## Security Considerations

1. **Commit-Reveal Scheme**: Prevents vote manipulation by hiding votes during commit phase
2. **Economic Incentives**: Deposits and rewards align participant incentives
3. **Input Validation**: Comprehensive validation of all function parameters
4. **Balance Checking**: Ensures users have sufficient tokens before operations
5. **Reentrancy Protection**: State updates occur before external calls
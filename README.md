# Multi-Signature Wallet with Bitcoin Integration

A robust Clarity smart contract implementing a multi-signature wallet system with integrated Bitcoin transaction tracking for the Stacks blockchain.

## Overview

This smart contract enables secure fund management requiring multiple authorized signers to approve transactions before execution. It supports both STX transfers and Bitcoin-linked transactions with comprehensive security features.

## Key Features

### 🔐 Multi-Signature Security
- **Configurable Threshold**: Set the minimum number of signatures required (default: 2)
- **Multiple Signers**: Support for up to 10 authorized signers
- **Signature Revocation**: Signers can revoke their approval before execution
- **Owner Controls**: Contract owner manages signers and security settings

### 💰 Transaction Management
- **STX Transfers**: Propose and execute STX token transfers
- **Bitcoin Integration**: Track BTC transactions with hash recording and confirmation
- **Transaction Expiry**: Automatic expiration with configurable timeouts (max ~1 year)
- **Memo Support**: Add notes to transactions (256 characters)
- **Transaction History**: Complete audit trail with block height tracking

### 🛡️ Security Features
- **Wallet Pause/Unpause**: Emergency stop functionality
- **Duplicate Prevention**: Protects against double-signing
- **Expired Transaction Blocking**: Prevents stale transaction execution
- **Principal Validation**: Ensures valid recipients and prevents self-transfers
- **Amount Validation**: All transfers require positive amounts

## Contract Architecture

### Data Structures

**Signers Map**
```clarity
principal => bool
```
Tracks authorized wallet signers.

**Transactions Map**
```clarity
uint => {
  recipient: principal,
  amount: uint,
  btc-amount: optional uint,
  btc-recipient: optional buff,
  executed: bool,
  signatures: uint,
  created-at: uint,
  expiry: uint,
  memo: string-ascii
}
```

**BTC Transactions Map**
```clarity
uint => {
  btc-tx-hash: buff,
  amount: uint,
  confirmed: bool,
  block-height: uint
}
```

## Core Functions

### Signer Management (Owner Only)

**`add-signer`**
```clarity
(add-signer (new-signer principal))
```
Add a new authorized signer to the wallet.

**`remove-signer`**
```clarity
(remove-signer (signer principal))
```
Remove an authorized signer (cannot remove self).

**`update-threshold`**
```clarity
(update-threshold (new-threshold uint))
```
Update the required signature threshold (1-10).

**`initialize-signers`**
```clarity
(initialize-signers (signer-list (list 10 principal)))
```
Batch initialize multiple signers at deployment.

### Transaction Workflow

**Step 1: Propose Transaction**
```clarity
(propose-transaction 
  (recipient principal)
  (amount uint)
  (expiry-blocks uint)
  (memo (string-ascii 256))
)
```
Creates a new transaction proposal. Returns transaction ID.

**Step 2: Sign Transaction**
```clarity
(sign-transaction (tx-id uint))
```
Signers approve the transaction. Each signer can only sign once.

**Step 3: Execute Transaction**
```clarity
(execute-transaction (tx-id uint))
```
Execute when signature threshold is met. Transfers STX to recipient.

### Bitcoin Integration

**`propose-btc-transaction`**
```clarity
(propose-btc-transaction
  (recipient principal)
  (stx-amount uint)
  (btc-amount uint)
  (btc-recipient (buff 40))
  (expiry-blocks uint)
  (memo (string-ascii 256))
)
```
Propose a transaction with Bitcoin tracking data.

**`record-btc-transaction`**
```clarity
(record-btc-transaction
  (tx-id uint)
  (btc-tx-hash (buff 32))
  (btc-amount uint)
  (block-height-recorded uint)
)
```
Record Bitcoin transaction details for tracking.

**`confirm-btc-transaction`**
```clarity
(confirm-btc-transaction (tx-id uint))
```
Mark a Bitcoin transaction as confirmed.

### Utility Functions

**`deposit`**
```clarity
(deposit (amount uint))
```
Deposit STX tokens into the wallet.

**`revoke-signature`**
```clarity
(revoke-signature (tx-id uint))
```
Remove your signature from an unexecuted transaction.

**`toggle-wallet-status`**
```clarity
(toggle-wallet-status)
```
Pause or unpause wallet operations (owner only).

**`get-balance`**
```clarity
(get-balance)
```
Check the wallet's STX balance.

## Usage Example

### 1. Deploy and Initialize
```clarity
;; Deploy contract
;; Initialize signers
(contract-call? .multisig-wallet initialize-signers 
  (list 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
        'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
        'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC))
```

### 2. Propose Transaction
```clarity
(contract-call? .multisig-wallet propose-transaction
  'ST1RECIPIENT...
  u1000000  ;; 1 STX
  u144      ;; ~1 day expiry
  "Payment for services")
;; Returns: (ok u0)  ;; Transaction ID
```

### 3. Signers Approve
```clarity
;; Signer 1
(contract-call? .multisig-wallet sign-transaction u0)

;; Signer 2
(contract-call? .multisig-wallet sign-transaction u0)
```

### 4. Execute Transaction
```clarity
(contract-call? .multisig-wallet execute-transaction u0)
;; Transfers funds if threshold met
```

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | err-owner-only | Only contract owner can perform this action |
| u101 | err-not-signer | Caller is not an authorized signer |
| u102 | err-invalid-threshold | Invalid signature threshold value |
| u103 | err-tx-not-found | Transaction does not exist |
| u104 | err-already-signed | Signer has already signed this transaction |
| u105 | err-already-executed | Transaction has already been executed |
| u106 | err-insufficient-signatures | Not enough signatures to execute |
| u107 | err-invalid-amount | Amount must be greater than zero |
| u108 | err-transfer-failed | STX transfer operation failed |
| u109 | err-signer-exists | Signer already exists |
| u110 | err-cannot-remove-self | Cannot remove yourself as signer |
| u112 | err-expired | Transaction has expired |
| u113 | err-invalid-principal | Invalid principal address |
| u114 | err-invalid-expiry | Invalid expiry value |

## Security Considerations

### Best Practices
- **Threshold Selection**: Set threshold based on security needs (recommended: 2-of-3 or 3-of-5)
- **Signer Distribution**: Distribute keys across different parties/locations
- **Expiry Management**: Use reasonable expiry periods (144 blocks ≈ 1 day)
- **Regular Audits**: Review pending and executed transactions regularly

### Limitations
- Maximum 10 signers supported
- Maximum expiry: 52,560 blocks (~1 year)
- No transaction cancellation after execution
- Signers cannot be removed while transactions are pending

## Development

### Prerequisites
- Clarity CLI or Clarinet
- Stacks blockchain node (testnet/mainnet)

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy --testnet
```

## Contract Statistics
- **Total Lines**: 298
- **Functions**: 20 public, 3 private, 7 read-only
- **Storage Maps**: 4
- **Data Variables**: 4


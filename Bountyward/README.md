# Bountyward - Contributor Rewards Distribution for Stacks

A Clarity smart contract for managing bounty streams and distributing rewards to project contributors on the Stacks blockchain.

## Overview

Bountyward enables project initiators to create reward distribution streams for their contributors based on weighted allocations. The contract manages proportional STX token distribution, tracks claimed rewards, and provides flexible stream management capabilities.

## Features

- **Stream Creation**: Initialize bounty streams with custom project titles and contributor lists
- **Weighted Distribution**: Allocate rewards based on contributor weights (percentage-based using basis points)
- **Flexible Reward Release**: Support for both dynamic (sender balance) and fixed bounty pool distributions
- **Stream Management**: Toggle stream status and update contributor weights
- **Multi-Stream Support**: Initiators can manage multiple streams simultaneously
- **Transparent Tracking**: Track total rewards claimed by each contributor

## Key Concepts

### Weight System
Weights use a basis point system where 10,000 = 100%. This allows for precise percentage allocations:
- 5000 = 50%
- 2500 = 25%
- 1000 = 10%
- 100 = 1%

### Stream Lifecycle
1. **Initialize**: Create a stream with contributors and their weights
2. **Active**: Stream is active and can receive reward distributions
3. **Release Rewards**: Distribute STX tokens proportionally to contributors
4. **Toggle Status**: Pause/resume stream as needed
5. **Update Weights**: Adjust contributor allocations over time

## Smart Contract Structure

### Constants
```clarity
stream-admin: tx-sender
Error codes: err-admin-restricted (u400) through err-reward-amount-invalid (u408)
```

### Data Storage

**bounty-streams**: Stores stream metadata
- `initiator`: Stream creator's principal
- `project-title`: Project name (max 50 characters)
- `active-status`: Boolean flag for stream status

**stream-contributors**: Tracks individual contributor data
- `weight`: Contributor's allocation weight
- `rewards-claimed`: Total STX claimed by contributor

**initiator-streams**: Maps initiators to their stream IDs
**initiator-stream-count**: Tracks number of streams per initiator

## Public Functions

### initialize-stream
Creates a new bounty stream with contributors.

**Parameters:**
- `project-title` (string-ascii 50): Name of the project
- `contributors` (list 20): List of contributor objects with `contributor` (principal) and `weight` (uint)

**Returns:** `(ok stream-id)` or error

**Validations:**
- Contributors list must not be empty
- Total weights must sum to exactly 10,000 (100%)

**Example:**
```clarity
(contract-call? .bountystream initialize-stream 
  "My Project"
  (list 
    { contributor: 'SP123..., weight: u5000 }
    { contributor: 'SP456..., weight: u3000 }
    { contributor: 'SP789..., weight: u2000 }
  )
)
```

### release-rewards
Distributes rewards using the sender's entire STX balance.

**Parameters:**
- `stream-id` (uint): ID of the stream
- `contributors` (list 20): List of contributors with weights

**Returns:** `(ok true)` or error

**Validations:**
- Stream must exist and be active
- Sender must have STX balance > 0
- Weights must sum to 10,000

### release-rewards-fixed
Distributes a specific amount of STX tokens.

**Parameters:**
- `stream-id` (uint): ID of the stream
- `bounty-pool` (uint): Amount of STX to distribute (in microSTX)
- `contributors` (list 20): List of contributors with weights

**Returns:** `(ok true)` or error

**Validations:**
- Stream must exist and be active
- Bounty pool must be > 0
- Sender must have sufficient balance
- Weights must sum to 10,000

**Example:**
```clarity
(contract-call? .bountystream release-rewards-fixed
  u0
  u1000000 ;; 1 STX in microSTX
  (list 
    { contributor: 'SP123..., weight: u5000 }
    { contributor: 'SP456..., weight: u5000 }
  )
)
```

### toggle-stream-status
Toggles the active status of a stream (pause/resume).

**Parameters:**
- `stream-id` (uint): ID of the stream

**Returns:** `(ok true)` or error

**Access:** Only stream initiator

### update-contributor-weight
Updates a specific contributor's weight allocation.

**Parameters:**
- `stream-id` (uint): ID of the stream
- `contributor` (principal): Contributor's address
- `updated-weight` (uint): New weight value

**Returns:** `(ok true)` or error

**Access:** Only stream initiator

**Validations:**
- Weight must be ≤ 10,000

## Read-Only Functions

### retrieve-stream
Returns stream metadata for a given stream ID.

### retrieve-contributor-data
Returns contributor data (weight and rewards claimed) for a specific stream and contributor.

### retrieve-initiator-stream
Gets a specific stream ID for an initiator by position.

### retrieve-initiator-stream-count
Returns the total number of streams created by an initiator.

### get-stream-id-counter
Returns the current stream ID counter.

### compute-reward
Calculates reward amount based on bounty pool and weight.

**Parameters:**
- `bounty-pool` (uint): Total pool amount
- `weight-value` (uint): Contributor weight

**Returns:** Calculated reward amount

## Usage Examples

### Creating a Stream
```clarity
;; Initialize a stream with 3 contributors
(contract-call? .bountystream initialize-stream
  "DeFi Protocol Q1"
  (list 
    { contributor: 'SP1K1A1PMGW2ZJCNF46NWZWHG8TS1D23EGH1KNK6N, weight: u5000 }
    { contributor: 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7, weight: u3000 }
    { contributor: 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE, weight: u2000 }
  )
)
;; Returns: (ok u0) - Stream ID 0 created
```

### Distributing Rewards
```clarity
;; Distribute 10 STX to contributors
(contract-call? .bountystream release-rewards-fixed
  u0 ;; stream-id
  u10000000 ;; 10 STX in microSTX
  (list 
    { contributor: 'SP1K1A1PMGW2ZJCNF46NWZWHG8TS1D23EGH1KNK6N, weight: u5000 }
    { contributor: 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7, weight: u3000 }
    { contributor: 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE, weight: u2000 }
  )
)
;; Distributes: 5 STX (50%), 3 STX (30%), 2 STX (20%)
```

### Querying Stream Data
```clarity
;; Get stream information
(contract-call? .bountystream retrieve-stream u0)

;; Get contributor rewards claimed
(contract-call? .bountystream retrieve-contributor-data 
  u0 
  'SP1K1A1PMGW2ZJCNF46NWZWHG8TS1D23EGH1KNK6N
)
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u400 | err-admin-restricted | Admin-only operation |
| u401 | err-stream-not-found | Stream does not exist |
| u402 | err-stream-already-exists | Stream already exists |
| u403 | err-invalid-weight | Invalid weight value or sum |
| u404 | err-invalid-contributors | Invalid contributors list |
| u405 | err-access-denied | Unauthorized access |
| u406 | err-funds-insufficient | Insufficient balance |
| u407 | err-reward-failed | Reward transfer failed |
| u408 | err-reward-amount-invalid | Invalid reward amount |

## Limitations

- Maximum 20 contributors per stream
- Project titles limited to 50 ASCII characters
- Weights must always sum to exactly 10,000 (100%)
- Stream IDs are auto-incremented and cannot be reused

## Security Considerations

1. **Access Control**: Only stream initiators can toggle status and update weights
2. **Balance Validation**: Checks sender balance before reward distribution
3. **Weight Validation**: Ensures weights always sum to 100% to prevent over/under allocation
4. **Transfer Safety**: Uses Clarity's built-in `stx-transfer?` with error handling

## Best Practices

1. **Double-check weights**: Ensure weights sum to 10,000 before calling functions
2. **Test with small amounts**: Start with small bounty pools to verify distribution
3. **Keep contributor lists consistent**: Use the same contributor list and weights when releasing rewards
4. **Monitor rewards claimed**: Use read-only functions to track historical distributions
5. **Pause before updates**: Toggle stream to inactive before making significant weight changes

## Development

### Testing
Test all functions with various scenarios:
- Edge cases (single contributor, maximum contributors)
- Weight distributions (equal, unequal, extreme ratios)
- Error conditions (invalid weights, insufficient funds)
- Multiple reward releases on the same stream

### Deployment
Deploy to Stacks blockchain using Clarinet or Stacks CLI. Ensure proper testing on testnet before mainnet deployment.
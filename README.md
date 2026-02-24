# SpiceVault

A mint-and-verify protocol for spice batch authenticity built on the Stacks blockchain. SpiceVault anchors anti-counterfeit origin proofs on-chain at the source, enabling producers, verifiers, distributors, and retailers to establish and track an immutable provenance chain for premium spice batches.

---

## Features

- **On-chain batch minting** — registered producers mint a unique proof for each spice batch, recording origin, harvest details, weight, and lot code
- **Third-party verification** — registered auditors independently verify batches and assign a quality grade
- **Custody chain tracking** — verified batches can be transferred between owners (producer to distributor to retailer), with each transfer recorded on-chain
- **Revocation** — producers or the contract owner can revoke a batch if fraud or quality issues are discovered
- **IPFS document anchoring** — each batch references an off-chain lab report or certificate via IPFS hash, updatable before verification
- **Lot-code lookup** — supply chain participants can verify a lot code against a batch ID to confirm authenticity instantly
- **Full provenance queries** — a single read call returns the complete history of a batch including verification and transfer count
- **Protocol fee** — a configurable STX fee is collected on each mint to fund protocol operations

---

## Supported Spice Types

| Constant | Value |
|---|---|
| `SPICE-TYPE-SAFFRON` | 1 |
| `SPICE-TYPE-VANILLA` | 2 |
| `SPICE-TYPE-CARDAMOM` | 3 |
| `SPICE-TYPE-TURMERIC` | 4 |
| `SPICE-TYPE-PEPPER` | 5 |
| `SPICE-TYPE-CINNAMON` | 6 |
| `SPICE-TYPE-CLOVE` | 7 |
| `SPICE-TYPE-OTHER` | 99 |

---

## Batch Statuses

| Constant | Value | Meaning |
|---|---|---|
| `STATUS-PENDING` | 0 | Minted, awaiting verifier review |
| `STATUS-VERIFIED` | 1 | Approved by a registered verifier |
| `STATUS-REVOKED` | 2 | Invalidated by producer or contract owner |

---

## Contract Functions

### Admin

#### `set-protocol-fee`
```
(set-protocol-fee (new-fee uint))
```
Updates the STX fee (in microSTX) charged on each batch mint. Only callable by the contract owner.

---

#### `set-fee-recipient`
```
(set-fee-recipient (new-recipient principal))
```
Updates the principal that receives protocol fees. Only callable by the contract owner.

---

### Producer Management

#### `register-producer`
```
(register-producer (addr principal) (name (string-ascii 64)) (country (string-ascii 32)) (region (string-ascii 64)))
```
Registers a spice producer, enabling them to mint batches. Owner-gated to enforce KYC before participation. `name` and `country` must be non-empty.

---

#### `deactivate-producer`
```
(deactivate-producer (addr principal))
```
Marks a registered producer as inactive, preventing them from minting new batches. Only callable by the contract owner.

---

#### `reactivate-producer`
```
(reactivate-producer (addr principal))
```
Restores a previously deactivated producer to active status. Only callable by the contract owner.

---

### Verifier Management

#### `register-verifier`
```
(register-verifier (addr principal) (name (string-ascii 64)) (organization (string-ascii 64)))
```
Registers a third-party auditor authorized to verify batches. `name` must be non-empty. Only callable by the contract owner.

---

#### `deactivate-verifier`
```
(deactivate-verifier (addr principal))
```
Marks a registered verifier as inactive, preventing them from verifying new batches. Only callable by the contract owner.

---

### Batch Minting

#### `mint-batch`
```
(mint-batch
  (spice-type uint)
  (variety (string-ascii 64))
  (harvest-year uint)
  (harvest-season (string-ascii 16))
  (origin-country (string-ascii 32))
  (origin-region (string-ascii 64))
  (weight-grams uint)
  (lot-code (string-ascii 32))
  (ipfs-hash (string-ascii 64)))
```
Creates a new on-chain batch proof. Callable only by registered, active producers. Collects the current protocol fee in STX from the caller. Returns the new `batch-id` on success.

- `spice-type` must be one of the defined spice type constants
- `harvest-season` is a free-form label such as `"spring"` or `"autumn"`
- `ipfs-hash` should point to an off-chain lab report or certificate
- `lot-code` is the producer's internal batch identifier

---

### Batch Verification

#### `verify-batch`
```
(verify-batch (batch-id uint) (grade (string-ascii 8)) (notes (string-ascii 256)))
```
Marks a pending batch as verified and records the grade and notes. Callable only by registered, active verifiers. A batch can only be verified once. Example grades: `"A+"`, `"A"`, `"B"`.

---

#### `revoke-batch`
```
(revoke-batch (batch-id uint) (reason (string-ascii 128)))
```
Revokes a batch, marking it as invalid. Callable by the original producer of the batch or the contract owner. A batch that is already revoked cannot be revoked again.

---

### Batch Transfer

#### `transfer-batch`
```
(transfer-batch (batch-id uint) (recipient principal))
```
Transfers ownership of a verified batch to a new principal, recording the custody change on-chain. Only the current batch owner can call this. The batch must have `STATUS-VERIFIED`; pending or revoked batches cannot be transferred.

---

### Update Functions

#### `update-batch-ipfs`
```
(update-batch-ipfs (batch-id uint) (new-ipfs-hash (string-ascii 64)))
```
Replaces the IPFS hash on a batch, for example to attach an updated lab report. Callable only by the original producer. The batch must still be in `STATUS-PENDING`; once verified the document reference is immutable.

---

### Read-Only Functions

#### `get-batch`
```
(get-batch (batch-id uint))
```
Returns the full data map entry for a batch, or `none` if not found.

---

#### `get-batch-verification`
```
(get-batch-verification (batch-id uint))
```
Returns the verification record for a batch (verifier, grade, notes, block), or `none` if the batch has not been verified.

---

#### `get-producer`
```
(get-producer (addr principal))
```
Returns the producer record for the given principal, or `none` if not registered.

---

#### `get-verifier`
```
(get-verifier (addr principal))
```
Returns the verifier record for the given principal, or `none` if not registered.

---

#### `is-authentic`
```
(is-authentic (batch-id uint))
```
Returns `true` if the batch exists and has `STATUS-VERIFIED`, `false` otherwise. Primary authenticity check for integration.

---

#### `get-batch-status-label`
```
(get-batch-status-label (batch-id uint))
```
Returns `(ok "pending")`, `(ok "verified")`, or `(ok "revoked")` for the given batch. Returns `ERR-BATCH-NOT-FOUND` if the batch does not exist.

---

#### `get-transfer-count`
```
(get-transfer-count (batch-id uint))
```
Returns the number of times a batch has been transferred between owners.

---

#### `get-owner-batch-at`
```
(get-owner-batch-at (owner principal) (index uint))
```
Returns the batch ID at the given index in an owner's portfolio, or `none` if out of range.

---

#### `get-owner-batch-count`
```
(get-owner-batch-count (owner principal))
```
Returns the total number of batches associated with an owner's address.

---

#### `get-protocol-stats`
```
(get-protocol-stats)
```
Returns a summary tuple with `total-batches`, `total-verified`, `total-revoked`, `next-batch-id`, `protocol-fee`, and `fee-recipient`.

---

#### `verify-lot-code`
```
(verify-lot-code (batch-id uint) (lot-code (string-ascii 32)))
```
Supply chain lookup helper. Returns a tuple with:
- `match` — whether the provided lot code matches the batch record
- `authentic` — whether the batch is verified
- `producer` — the producer's principal
- `spice-type` — the spice type constant
- `origin-country` — the declared country of origin

---

#### `get-provenance`
```
(get-provenance (batch-id uint))
```
Returns a complete provenance summary for a batch including all origin fields, current owner, transfer count, and the embedded verification record. Use this as a single-call audit endpoint.

---

## Error Codes

| Constant | Code | Description |
|---|---|---|
| `ERR-NOT-OWNER` | u100 | Caller is not the contract owner |
| `ERR-NOT-AUTHORIZED` | u101 | Caller lacks permission for this action |
| `ERR-BATCH-NOT-FOUND` | u102 | No batch exists with the given ID |
| `ERR-BATCH-ALREADY-EXISTS` | u103 | Batch ID already registered |
| `ERR-BATCH-ALREADY-VERIFIED` | u104 | Batch has already been verified |
| `ERR-BATCH-REVOKED` | u105 | Batch has been revoked |
| `ERR-INVALID-PARAMS` | u106 | One or more parameters failed validation |
| `ERR-PRODUCER-NOT-REGISTERED` | u107 | Producer is not registered |
| `ERR-PRODUCER-ALREADY-REGISTERED` | u108 | Producer address already exists |
| `ERR-VERIFIER-NOT-REGISTERED` | u109 | Verifier is not registered |
| `ERR-VERIFIER-ALREADY-REGISTERED` | u110 | Verifier address already exists |
| `ERR-NOT-BATCH-OWNER` | u111 | Caller does not own this batch |
| `ERR-TRANSFER-FAILED` | u112 | STX transfer failed |
| `ERR-BATCH-NOT-VERIFIED` | u113 | Batch must be verified before transfer |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- [Node.js](https://nodejs.org/) 18 or later (for Clarinet JS SDK tests)
- [Stacks CLI](https://github.com/hirosystems/stacks.js) (optional, for mainnet deployment)

### Setup

1. Clone the repository:

```bash
git clone https://github.com/your-org/spicevault.git
cd spicevault
```

2. Install Clarinet dependencies:

```bash
clarinet install
```

3. Verify the project structure:

```bash
clarinet check
```

This runs the Clarity static analyzer and confirms all contracts are well-formed.

---

## Running Tests

```bash
clarinet test
```

To run with a coverage report:

```bash
clarinet test --coverage
```

---

## Local Development

Start the Clarinet console to interact with the contract in a local sandbox:

```bash
clarinet console
```

Example session — register a producer and mint a batch:

```clarity
;; Register a producer (as contract owner)
(contract-call? .spice-vault register-producer
  'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5
  "Atlas Saffron Farm"
  "Iran"
  "Khorasan")

;; Mint a batch (as the registered producer)
::set_tx_sender ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5
(contract-call? .spice-vault mint-batch
  u1
  "Super Negin"
  u2024
  "autumn"
  "Iran"
  "Khorasan Razavi"
  u500000
  "LOT-2024-001"
  "QmXyz...")
```

---

## Deployment

### Testnet

1. Configure your deployer account in `settings/Testnet.toml` with a funded testnet address.

2. Deploy using Clarinet:

```bash
clarinet deployments apply --testnet
```

3. Confirm deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet

1. Configure your deployer account in `settings/Mainnet.toml`. Ensure the account holds sufficient STX to cover deployment fees.

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

4. After deployment, call `set-fee-recipient` and `set-protocol-fee` to configure protocol economics before registering producers.

---

## License

MIT
# TinkerSafe

A Stacks smart contract that serves as a toy manufacturing compliance engine. TinkerSafe consolidates safety testing results, material sourcing declarations, and regulatory sign-offs into a single immutable, on-chain verifiable record anchored to Stacks block height.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
  - [Roles](#roles)
  - [Product Lifecycle](#product-lifecycle)
  - [Bitmask Constants](#bitmask-constants)
- [Contract Functions](#contract-functions)
  - [Admin: Inspector Management](#admin-inspector-management)
  - [Admin: Manufacturer Management](#admin-manufacturer-management)
  - [Admin: Supplier Management](#admin-supplier-management)
  - [Manufacturer: Product Registration](#manufacturer-product-registration)
  - [Manufacturer: Material Sourcing](#manufacturer-material-sourcing)
  - [Inspector: Material Review](#inspector-material-review)
  - [Inspector: Safety Testing](#inspector-safety-testing)
  - [Inspector: Regulatory Sign-off](#inspector-regulatory-sign-off)
  - [Inspector: Final Approval and Rejection](#inspector-final-approval-and-rejection)
  - [Recall](#recall)
  - [Read-Only Queries](#read-only-queries)
- [Error Codes](#error-codes)
- [Installation](#installation)
- [Running Tests](#running-tests)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)

---

## Overview

TinkerSafe enforces a structured, multi-party compliance workflow for toy products before they reach consumers. Each product record travels through a defined lifecycle — from draft submission through safety testing and material approval to final regulatory sign-off — and every state transition is permanently recorded on the Stacks blockchain.

Once a product record is finalized (approved or rejected), it cannot be modified. Approvals carry a block-height expiry and can be revoked via a safety recall at any time by the contract owner or any active inspector.

---

## Features

- **Multi-role access control** — distinct permissions for contract owner, registered manufacturers, accredited inspectors, and approved suppliers.
- **Structured product lifecycle** — enforced state machine: Draft → Under Review → Approved / Rejected / Recalled.
- **Bitmask-based test tracking** — six safety test categories (mechanical, chemical, flammability, electrical, choking, noise) tracked with bitwise operations; each test type can only be submitted once per product.
- **Material sourcing declarations** — manufacturers declare every material with supplier provenance and RoHS/REACH substance report references; inspectors approve or reject each declaration individually.
- **Regulatory sign-off audit trail** — append-only sign-off log per product supporting multiple inspectors and multiple compliance standards simultaneously.
- **Time-bounded approvals** — every approved product receives a `valid-until` block height (maximum approximately one year); `is-product-valid` reflects real-time expiry.
- **Safety recalls** — contract owner or any active inspector can recall an approved product, permanently moving it to the RECALLED state with an immutable recall record.
- **Off-chain document references** — optional IPFS CID field on each product links to technical documentation without storing large files on-chain.
- **Pagination-friendly indexes** — manufacturer products, product tests, product materials, and regulatory sign-offs are indexed by sequential integer for efficient client-side iteration.
- **Global counters** — read-only nonces expose total products, tests, and materials registered across the contract.

---

## Architecture

### Roles

| Role | How assigned | Capabilities |
|---|---|---|
| Contract Owner | Set at deploy time (`tx-sender`) | Register/deactivate all principals; issue recalls |
| Manufacturer | Registered by contract owner | Register products; declare materials; submit for review |
| Inspector | Registered by contract owner with a standards bitmask | Submit test results; approve/reject materials; add sign-offs; issue final approval/rejection; issue recalls |
| Supplier | Registered by contract owner | Referenced by manufacturer in material declarations |

### Product Lifecycle

```
DRAFT  -->  UNDER-REVIEW  -->  APPROVED  -->  RECALLED
                     \
                      -->  REJECTED
```

- **DRAFT (u0)** — created by manufacturer; IPFS hash may be updated; materials may be declared.
- **UNDER-REVIEW (u1)** — submitted by manufacturer; materials may still be declared; inspectors may submit tests, approve/reject materials, and add sign-offs.
- **APPROVED (u2)** — issued by inspector after all required tests pass and all declared materials are approved; carries a block-height expiry.
- **REJECTED (u3)** — issued by inspector; terminal state; a new product registration is required.
- **RECALLED (u4)** — issued by contract owner or inspector on an approved product; terminal state.

### Bitmask Constants

**Safety test types** (`required-tests` / `tests-passed` fields):

| Constant | Value | Description |
|---|---|---|
| `TEST-MECHANICAL` | `u1` | Mechanical and physical properties |
| `TEST-CHEMICAL` | `u2` | Chemical substance limits |
| `TEST-FLAMMABILITY` | `u4` | Flammability resistance |
| `TEST-ELECTRICAL` | `u8` | Electrical safety |
| `TEST-CHOKING` | `u16` | Small parts / choking hazard |
| `TEST-NOISE` | `u32` | Noise emission levels |

**Compliance standards** (`target-markets` / `standard` fields):

| Constant | Value | Description |
|---|---|---|
| `STANDARD-ASTM-F963` | `u1` | US ASTM F963 toy safety |
| `STANDARD-EN71` | `u2` | EU EN 71 toy safety |
| `STANDARD-ISO-8124` | `u4` | International ISO 8124 |
| `STANDARD-CPSC` | `u8` | US Consumer Product Safety Commission |

**Test result codes**:

| Constant | Value |
|---|---|
| `RESULT-PENDING` | `u0` |
| `RESULT-PASS` | `u1` |
| `RESULT-FAIL` | `u2` |
| `RESULT-WAIVED` | `u3` |

**Age ratings**: `AGE-0-PLUS (u0)`, `AGE-3-PLUS (u3)`, `AGE-6-PLUS (u6)`, `AGE-8-PLUS (u8)`, `AGE-14-PLUS (u14)`.

---

## Contract Functions

### Admin: Inspector Management

#### `register-inspector`

Registers a new accredited testing lab or regulatory body.

| Parameter | Type | Description |
|---|---|---|
| `inspector` | `principal` | Stacks address of the inspector |
| `name` | `string-ascii 128` | Display name of the organization |
| `accreditation` | `string-ascii 128` | Accreditation body and reference |
| `standards-mask` | `uint` | Bitmask of `STANDARD-*` values this inspector may certify |

Returns `(ok principal)` on success.  
Caller must be contract owner. Fails with `ERR-ALREADY-EXISTS` if the principal is already registered.

---

#### `deactivate-inspector`

Prevents an inspector from submitting further test results or sign-offs. Does not affect existing records.

| Parameter | Type | Description |
|---|---|---|
| `inspector` | `principal` | Inspector to deactivate |

Returns `(ok true)`.  
Caller must be contract owner.

---

#### `reactivate-inspector`

Restores an inactive inspector to active status.

| Parameter | Type | Description |
|---|---|---|
| `inspector` | `principal` | Inspector to reactivate |

Returns `(ok true)`.  
Caller must be contract owner.

---

### Admin: Manufacturer Management

#### `register-manufacturer`

Registers a toy manufacturer, enabling them to create product records.

| Parameter | Type | Description |
|---|---|---|
| `manufacturer` | `principal` | Stacks address of the manufacturer |
| `company-name` | `string-ascii 128` | Legal company name |
| `country` | `string-ascii 64` | Country of incorporation |
| `license-number` | `string-ascii 64` | Manufacturing license or registration number |

Returns `(ok principal)` on success.  
Caller must be contract owner.

---

#### `deactivate-manufacturer`

Prevents a manufacturer from registering new products.

| Parameter | Type | Description |
|---|---|---|
| `manufacturer` | `principal` | Manufacturer to deactivate |

Returns `(ok true)`.

---

#### `reactivate-manufacturer`

Restores an inactive manufacturer.

| Parameter | Type | Description |
|---|---|---|
| `manufacturer` | `principal` | Manufacturer to reactivate |

Returns `(ok true)`.

---

### Admin: Supplier Management

#### `register-supplier`

Registers a material supplier, allowing manufacturers to reference them in material declarations.

| Parameter | Type | Description |
|---|---|---|
| `supplier` | `principal` | Stacks address of the supplier |
| `company-name` | `string-ascii 128` | Legal company name |
| `country` | `string-ascii 64` | Country of operation |
| `certifications` | `string-ascii 256` | Relevant certifications held (e.g., ISO 9001, RoHS) |

Returns `(ok principal)` on success.  
Caller must be contract owner.

---

#### `deactivate-supplier`

Prevents a supplier from being referenced in new material declarations.

| Parameter | Type | Description |
|---|---|---|
| `supplier` | `principal` | Supplier to deactivate |

Returns `(ok true)`.

---

#### `reactivate-supplier`

Restores an inactive supplier.

| Parameter | Type | Description |
|---|---|---|
| `supplier` | `principal` | Supplier to reactivate |

Returns `(ok true)`.

---

### Manufacturer: Product Registration

#### `register-product`

Creates a new product compliance record in DRAFT status. Returns the auto-assigned product ID.

| Parameter | Type | Description |
|---|---|---|
| `product-name` | `string-ascii 128` | Consumer-facing product name |
| `model-number` | `string-ascii 64` | Internal model or SKU |
| `description` | `string-ascii 256` | Brief product description |
| `age-rating` | `uint` | One of the `AGE-*` constants |
| `target-markets` | `uint` | Bitmask of `STANDARD-*` markets targeted |
| `required-tests` | `uint` | Bitmask of `TEST-*` types required for this product |
| `ipfs-hash` | `string-ascii 128` | IPFS CID of technical documentation (empty string if none) |

Returns `(ok uint)` — the new product ID.  
Caller must be an active manufacturer.

---

#### `update-product-ipfs-hash`

Updates the IPFS document reference while the product is still in DRAFT status.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Target product |
| `ipfs-hash` | `string-ascii 128` | New IPFS CID |

Returns `(ok true)`.  
Caller must be the product's registered manufacturer. Product must be in DRAFT status.

---

#### `submit-product-for-review`

Advances a product from DRAFT to UNDER-REVIEW, locking the manufacturer out of further edits to the core record.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Product to submit |

Returns `(ok true)`.  
Caller must be the product's registered manufacturer. Product must be in DRAFT status.

---

### Manufacturer: Material Sourcing

#### `declare-material`

Declares a material used in the product, linking it to a registered supplier and a substance compliance report.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Product this material belongs to |
| `material-name` | `string-ascii 128` | Name of the material or component |
| `material-type` | `string-ascii 64` | Category (e.g., `plastic`, `paint`, `fabric`) |
| `supplier` | `principal` | Registered supplier providing this material |
| `origin-country` | `string-ascii 64` | Country of material origin |
| `substance-report` | `string-ascii 256` | RoHS/REACH or equivalent declaration reference |

Returns `(ok uint)` — the new material record ID.  
Caller must be the product's manufacturer. Product must be in DRAFT or UNDER-REVIEW status. Supplier must be active.

---

### Inspector: Material Review

#### `approve-material`

Marks a declared material record as compliant. Increments the product's `materials-approved` counter.

| Parameter | Type | Description |
|---|---|---|
| `material-id` | `uint` | Material record to approve |

Returns `(ok true)`.  
Caller must be an active inspector. The parent product must be in UNDER-REVIEW status. A material may only be approved once.

---

#### `reject-material`

Flags a material as non-compliant. The manufacturer must declare a replacement material with a new record.

| Parameter | Type | Description |
|---|---|---|
| `material-id` | `uint` | Material record to reject |
| `reason` | `string-ascii 256` | Explanation of non-compliance |

Returns `(ok true)`.  
Caller must be an active inspector. Parent product must be UNDER-REVIEW.

---

### Inspector: Safety Testing

#### `submit-test-result`

Records the outcome of a safety test. Each `test-type` may only be submitted once per product. A PASS or WAIVED result sets the corresponding bit in the product's `tests-passed` bitmask.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Product being tested |
| `test-type` | `uint` | One of the `TEST-*` bitmask constants |
| `test-name` | `string-ascii 128` | Descriptive test title |
| `standard` | `uint` | `STANDARD-*` constant under which the test was conducted |
| `result` | `uint` | `RESULT-PASS (u1)`, `RESULT-FAIL (u2)`, or `RESULT-WAIVED (u3)` |
| `score` | `uint` | Numeric score 0–100 (use `u0` when not applicable) |
| `notes` | `string-ascii 256` | Test methodology or observations |
| `waiver-reason` | `string-ascii 256` | Required explanation when `result` is `RESULT-WAIVED`; empty string otherwise |

Returns `(ok uint)` — the new test record ID.  
Caller must be an active inspector. Product must be UNDER-REVIEW. Duplicate `test-type` per product is rejected with `ERR-DUPLICATE-TEST`.

---

### Inspector: Regulatory Sign-off

#### `add-regulatory-signoff`

Appends an immutable sign-off entry to the product's audit trail. Multiple inspectors may sign off on different standards independently.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Product being signed off |
| `standard` | `uint` | `STANDARD-*` constant being attested |
| `comment` | `string-ascii 256` | Inspector's attestation comment |
| `approved` | `bool` | Whether this sign-off represents a positive or negative finding |

Returns `(ok uint)` — the sign-off index for this product.  
Caller must be an active inspector. Product must be UNDER-REVIEW.

---

### Inspector: Final Approval and Rejection

#### `approve-product`

Issues final APPROVED status. Requires all bits in `required-tests` to be set in `tests-passed`, and `material-count` to equal `materials-approved`.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Product to approve |
| `validity-blocks` | `uint` | Number of blocks the approval is valid for; maximum `52560` (approximately one year) |

Returns `(ok true)`.  
Caller must be an active inspector. Both `ERR-TESTS-INCOMPLETE` and `ERR-MATERIALS-INCOMPLETE` guards must pass.

---

#### `reject-product`

Issues final REJECTED status. This is a terminal state; the manufacturer must register a new product ID to restart compliance.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Product to reject |
| `reason` | `string-ascii 256` | Grounds for rejection |

Returns `(ok true)`.  
Caller must be an active inspector. Product must be UNDER-REVIEW.

---

### Recall

#### `recall-product`

Transitions an APPROVED product to RECALLED status and creates an immutable recall record.

| Parameter | Type | Description |
|---|---|---|
| `product-id` | `uint` | Product to recall |
| `reason` | `string-ascii 256` | Safety or compliance grounds for recall |
| `recall-ref` | `string-ascii 128` | External recall case number or regulatory reference |

Returns `(ok true)`.  
Caller must be the contract owner or an active inspector. Product must be in APPROVED status.

---

### Read-Only Queries

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-product` | `product-id uint` | `(optional {...})` | Full product record |
| `get-product-status-label` | `product-id uint` | `(ok string)` | Human-readable status string |
| `is-product-valid` | `product-id uint` | `bool` | True if APPROVED and not yet expired |
| `get-safety-test` | `test-id uint` | `(optional {...})` | Full test record by ID |
| `get-material-record` | `material-id uint` | `(optional {...})` | Full material record by ID |
| `get-inspector` | `inspector principal` | `(optional {...})` | Inspector registration record |
| `get-manufacturer` | `manufacturer principal` | `(optional {...})` | Manufacturer registration record |
| `get-supplier` | `supplier principal` | `(optional {...})` | Supplier registration record |
| `get-product-test-count` | `product-id uint` | `uint` | Number of tests submitted for a product |
| `get-product-test-at-index` | `product-id uint`, `index uint` | `(optional {...})` | Test record at a given index |
| `get-product-material-count` | `product-id uint` | `uint` | Number of materials declared for a product |
| `get-product-material-at-index` | `product-id uint`, `index uint` | `(optional {...})` | Material record at a given index |
| `get-regulatory-signoff` | `product-id uint`, `signoff-index uint` | `(optional {...})` | Sign-off entry at a given index |
| `get-regulatory-signoff-count` | `product-id uint` | `uint` | Total sign-offs for a product |
| `get-recall-record` | `product-id uint` | `(optional {...})` | Recall record if one exists |
| `get-manufacturer-product-count` | `manufacturer principal` | `uint` | Number of products registered by a manufacturer |
| `get-manufacturer-product-at-index` | `manufacturer principal`, `index uint` | `(optional {...})` | Product record at a given index for a manufacturer |
| `get-test-type-result` | `product-id uint`, `test-type uint` | `(optional {...})` | Test record for a specific test type on a product |
| `is-test-type-satisfied` | `product-id uint`, `test-type uint` | `bool` | True if the test type bit is set in `tests-passed` |
| `get-total-products` | — | `uint` | Cumulative products ever registered |
| `get-total-tests` | — | `uint` | Cumulative test records ever submitted |
| `get-total-materials` | — | `uint` | Cumulative material records ever declared |

---

## Error Codes

| Constant | Code | Meaning |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller does not have permission for this action |
| `ERR-ALREADY-EXISTS` | `u101` | Record already exists (duplicate registration or approval) |
| `ERR-NOT-FOUND` | `u102` | Requested record does not exist |
| `ERR-INVALID-STATUS` | `u103` | Product is not in the required status for this operation |
| `ERR-INVALID-PARAM` | `u104` | A parameter value is out of range or empty |
| `ERR-ALREADY-FINALIZED` | `u105` | Record has already been finalized |
| `ERR-TESTS-INCOMPLETE` | `u106` | Not all required test types have passed |
| `ERR-MATERIALS-INCOMPLETE` | `u107` | Not all declared materials have been approved |
| `ERR-NOT-INSPECTOR` | `u108` | Caller is not a registered active inspector |
| `ERR-NOT-MANUFACTURER` | `u109` | Caller is not a registered active manufacturer |
| `ERR-RECORD-EXPIRED` | `u110` | The compliance record has passed its validity window |
| `ERR-DUPLICATE-TEST` | `u111` | A test of this type has already been submitted for this product |
| `ERR-TEST-FAILED` | `u112` | A required test has a failing result |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- Node.js 18+ (for off-chain tooling and tests)
- Git

### Clone the repository

```bash
git clone https://github.com/your-org/tinkersafe.git
cd tinkersafe
```

### Install Clarinet

On macOS via Homebrew:

```bash
brew install clarinet
```

On Linux or Windows (via pre-built binary):

```bash
# Download the latest release from https://github.com/hirosystems/clarinet/releases
# and place the binary on your PATH
```

Verify the installation:

```bash
clarinet --version
```

### Initialize the project (if starting fresh)

```bash
clarinet new tinkersafe
cd tinkersafe
```

Place `tinkersafe.clar` inside the `contracts/` directory and register it in `Clarinet.toml`:

```toml
[contracts.tinkersafe]
path = "contracts/tinkersafe.clar"
```

---

## Running Tests

### Check contract syntax

```bash
clarinet check
```

### Launch the Clarinet REPL

The REPL allows you to call functions interactively against a local simulated chain.

```bash
clarinet console
```

Example session:

```clarity
;; Register a manufacturer (as contract owner / deployer)
(contract-call? .tinkersafe register-manufacturer
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  "Acme Toys Ltd"
  "US"
  "MFG-2024-001"
)

;; Switch to the manufacturer principal and register a product
::set_tx_sender ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
(contract-call? .tinkersafe register-product
  "Foam Rocket Kit"
  "FR-100"
  "Outdoor foam rocket launcher for children"
  u3
  u3
  u5
  ""
)
```

### Run automated tests

Place Vitest or Clarinet unit tests in `tests/`:

```bash
clarinet test
```

---

## Deployment

### Testnet deployment

1. Ensure your Stacks wallet is funded with testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Configure `Clarinet.toml` with your deployer address or use the Clarinet deployment plan generator:

```bash
clarinet deployments generate --testnet
```

3. Review the generated plan in `deployments/` and deploy:

```bash
clarinet deployments apply --testnet
```

4. Confirm the deployment in the [Stacks Explorer](https://explorer.hiro.so/?chain=testnet) by searching for your deployer address.

### Mainnet deployment

1. Ensure your mainnet wallet holds sufficient STX to cover transaction fees.

2. Generate a mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Review the plan carefully, then apply:

```bash
clarinet deployments apply --mainnet
```

The deployer (`tx-sender` at the time of deployment) becomes the permanent `CONTRACT-OWNER`. This address is set at deploy time and cannot be changed, so use a secured multi-sig or hardware wallet for mainnet deployments.

### Post-deployment setup

After deployment, the contract owner must perform the following before the system is operational:

1. Register all accredited inspectors with `register-inspector`, supplying the correct `standards-mask` bitmask for each.
2. Register all participating manufacturers with `register-manufacturer`.
3. Register all approved material suppliers with `register-supplier`.

Once at least one inspector, one manufacturer, and one supplier are registered and active, manufacturers can begin submitting product records.

---

## Security Considerations

- **Immutable ownership** — `CONTRACT-OWNER` is captured as a constant at deploy time. Deploying with a compromised or lost key permanently locks administrative functions. Use a hardware wallet or multi-sig setup.
- **Bitmask integrity** — `required-tests` and `tests-passed` rely on bitmask arithmetic. Ensure `test-type` values passed to `submit-test-result` are strictly one of the defined `TEST-*` power-of-two constants; composite bitmasks are not valid test types.
- **Approval expiry** — `is-product-valid` checks both APPROVED status and block-height expiry. On-chain integrations must call this function rather than reading `status` alone.
- **Rejected products are terminal** — there is no re-submission path for a rejected product. A new product registration (new product ID) is required. Build UIs that surface the rejection reason prominently.
- **Material replacement workflow** — rejecting a material does not decrement `material-count`. If a material is rejected and a replacement is declared, `material-count` will be higher than expected. `materials-approved` must still equal `material-count` before final approval can be issued, so either all original materials must eventually be approved or the rejected material's record should be accounted for in off-chain workflows.
- **No STX transfers** — this contract does not handle any token transfers. No `stx-transfer?` or token calls are present.
- **Inspector centralization** — all trust ultimately flows from `CONTRACT-OWNER`. Organizations deploying this contract should document their inspector vetting and key management procedures clearly.
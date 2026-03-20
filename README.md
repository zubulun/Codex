# Codex

Rare book authentication and publishing verification on the Stacks blockchain. Codex preserves edition details, print run limits, and complete ownership history for rare and collectible books in an immutable, trustless registry.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Contract Functions](#contract-functions)
  - [Publisher Management](#publisher-management)
  - [Authenticator Management](#authenticator-management)
  - [Book Registration](#book-registration)
  - [Copy Minting](#copy-minting)
  - [Authentication](#authentication)
  - [Ownership Transfer](#ownership-transfer)
  - [Admin](#admin)
  - [Read-Only Functions](#read-only-functions)
- [Error Reference](#error-reference)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Roles and Permissions](#roles-and-permissions)
- [Data Model](#data-model)
- [License](#license)

---

## Overview

Codex is a Clarity smart contract deployed on the Stacks blockchain that serves as a decentralized registry for rare books and collectible publications. Publishers register book editions with their complete bibliographic metadata. Individual numbered copies within a print run are minted as on-chain records and can be transferred between owners, with every change permanently recorded in a provenance chain. Trusted authenticators can certify copies as genuine, providing collectors with cryptographically verifiable provenance.

---

## Features

- **Publisher registry** — Any principal can register as a publisher; the contract owner can suspend or reactivate publishers.
- **Book registration** — Active publishers register editions with title, authors, ISBN, edition number, print-run cap, publication year, genre, and an off-chain metadata URI.
- **ISBN uniqueness** — Each ISBN can only be registered once, preventing duplicate records.
- **Print-run enforcement** — The number of minted copies can never exceed the declared print run (up to 1,000,000).
- **Numbered copy minting** — Publishers mint specific copy numbers within the declared print run and assign them to a recipient at mint time.
- **Book sealing** — Publishers can permanently close a book record to prevent further minting.
- **Provenance history** — Every ownership change, including the initial mint, is recorded in an indexed transfer history with block height and an optional note.
- **Third-party authentication** — The contract owner designates trusted authenticators who can certify (or revoke certification of) individual copies.
- **Ownership index** — On-chain lookup of whether a principal owns a specific numbered copy.
- **Protocol statistics** — Global counters for total books registered, copies minted, and transfers executed.
- **Metadata URI updates** — Publishers can update the off-chain metadata pointer (IPFS, Arweave, etc.) without re-registering the book.

---

## Architecture

```
Contract Owner
    |
    |-- Manages Publishers (activate / suspend)
    |-- Manages Authenticators (add / remove)
    |-- Admin copy condition updates
    |
Publishers
    |
    |-- Register Books (ISBN-unique editions)
    |-- Mint Numbered Copies (within print run)
    |-- Seal Books (lock further minting)
    |-- Update Metadata URI
    |
Authenticators
    |
    |-- Certify Copies (authenticate-copy)
    |-- Revoke Authentication
    |
Copy Owners
    |
    |-- Transfer Copies (with provenance notes)
```

---

## Contract Functions

### Publisher Management

#### `register-publisher`

```
(register-publisher (name (string-ascii 128)))
```

Registers the calling principal as a new publisher. Each principal may only register once.

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | `string-ascii 128` | Human-readable publisher name |

**Returns:** `(ok uint)` — the assigned publisher ID.

**Errors:** `ERR-PUBLISHER-EXISTS`, `ERR-INVALID-PARAMS`

---

#### `set-publisher-status`

```
(set-publisher-status (pub-id uint) (active bool))
```

Activates or suspends a publisher. Only the contract owner may call this function.

| Parameter | Type | Description |
|-----------|------|-------------|
| `pub-id` | `uint` | Publisher ID to update |
| `active` | `bool` | `true` to activate, `false` to suspend |

**Returns:** `(ok bool)`

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-PUBLISHER-NOT-FOUND`

---

### Authenticator Management

#### `add-authenticator`

```
(add-authenticator (addr principal))
```

Grants a principal the ability to authenticate and revoke authentication for copies. Only the contract owner may call this function.

| Parameter | Type | Description |
|-----------|------|-------------|
| `addr` | `principal` | Principal to designate as authenticator |

**Returns:** `(ok true)`

**Errors:** `ERR-NOT-AUTHORIZED`

---

#### `remove-authenticator`

```
(remove-authenticator (addr principal))
```

Revokes authenticator privileges from a principal. Only the contract owner may call this function.

| Parameter | Type | Description |
|-----------|------|-------------|
| `addr` | `principal` | Principal to remove |

**Returns:** `(ok true)`

**Errors:** `ERR-NOT-AUTHORIZED`

---

### Book Registration

#### `register-book`

```
(register-book
  (title          (string-ascii 128))
  (authors        (string-ascii 256))
  (isbn           (string-ascii 20))
  (edition        uint)
  (print-run      uint)
  (year-published uint)
  (genre          (string-ascii 64))
  (metadata-uri   (string-ascii 256))
)
```

Registers a new book edition on-chain. The caller must be an active publisher. The ISBN must not already be registered. The print run must be between 1 and 1,000,000.

| Parameter | Type | Description |
|-----------|------|-------------|
| `title` | `string-ascii 128` | Full title of the book |
| `authors` | `string-ascii 256` | Author or authors |
| `isbn` | `string-ascii 20` | International Standard Book Number (unique per registration) |
| `edition` | `uint` | Edition number, must be >= 1 |
| `print-run` | `uint` | Total copies in this print run (1 – 1,000,000) |
| `year-published` | `uint` | Year of publication |
| `genre` | `string-ascii 64` | Genre or category |
| `metadata-uri` | `string-ascii 256` | URI pointing to extended off-chain metadata |

**Returns:** `(ok uint)` — the assigned book ID.

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-PUBLISHER-NOT-FOUND`, `ERR-PUBLISHER-SUSPENDED`, `ERR-INVALID-TITLE`, `ERR-INVALID-ISBN`, `ERR-INVALID-EDITION`, `ERR-INVALID-PRINT-RUN`, `ERR-BOOK-ALREADY-EXISTS`

---

#### `seal-book`

```
(seal-book (book-id uint))
```

Permanently prevents any further copy minting for the specified book. Only the publisher who registered the book may call this. This action is irreversible.

| Parameter | Type | Description |
|-----------|------|-------------|
| `book-id` | `uint` | ID of the book to seal |

**Returns:** `(ok true)`

**Errors:** `ERR-BOOK-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-BOOK-SEALED`

---

#### `update-metadata-uri`

```
(update-metadata-uri (book-id uint) (new-uri (string-ascii 256)))
```

Updates the off-chain metadata URI for a registered book. Useful for migrating from one storage provider to another (e.g., from IPFS to Arweave). Only the registering publisher may call this.

| Parameter | Type | Description |
|-----------|------|-------------|
| `book-id` | `uint` | ID of the book to update |
| `new-uri` | `string-ascii 256` | New metadata URI |

**Returns:** `(ok true)`

**Errors:** `ERR-BOOK-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-INVALID-PARAMS`

---

### Copy Minting

#### `mint-copy`

```
(mint-copy
  (book-id         uint)
  (copy-number     uint)
  (recipient       principal)
  (condition       (string-ascii 32))
  (provenance-note (string-ascii 512))
)
```

Mints a specific numbered copy of a book and assigns it to a recipient. The copy number must be within the declared print run, must not have been previously minted, and the book must not be sealed. The initial mint is recorded as the first entry in the provenance history.

| Parameter | Type | Description |
|-----------|------|-------------|
| `book-id` | `uint` | ID of the registered book |
| `copy-number` | `uint` | Specific copy number within the print run (1 – print-run) |
| `recipient` | `principal` | Principal to receive initial ownership |
| `condition` | `string-ascii 32` | Physical condition description (e.g., "Fine", "Near Fine") |
| `provenance-note` | `string-ascii 512` | Initial provenance note recorded in history |

**Returns:** `(ok uint)` — the minted copy number.

**Errors:** `ERR-BOOK-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-PUBLISHER-NOT-FOUND`, `ERR-PUBLISHER-SUSPENDED`, `ERR-BOOK-SEALED`, `ERR-INVALID-COPY-NUMBER`, `ERR-COPY-ALREADY-MINTED`

---

### Authentication

#### `authenticate-copy`

```
(authenticate-copy (book-id uint) (copy-number uint))
```

Certifies a copy as genuine. The caller must be a registered authenticator. Records the authenticator's address and the block height at which authentication occurred.

| Parameter | Type | Description |
|-----------|------|-------------|
| `book-id` | `uint` | ID of the book |
| `copy-number` | `uint` | Copy number to authenticate |

**Returns:** `(ok true)`

**Errors:** `ERR-COPY-NOT-FOUND`, `ERR-NOT-AUTHORIZED`

---

#### `revoke-authentication`

```
(revoke-authentication (book-id uint) (copy-number uint))
```

Revokes the authentication status of a copy. Can be called by any registered authenticator or by the contract owner.

| Parameter | Type | Description |
|-----------|------|-------------|
| `book-id` | `uint` | ID of the book |
| `copy-number` | `uint` | Copy number to revoke |

**Returns:** `(ok true)`

**Errors:** `ERR-COPY-NOT-FOUND`, `ERR-NOT-AUTHORIZED`

---

### Ownership Transfer

#### `transfer-copy`

```
(transfer-copy
  (book-id     uint)
  (copy-number uint)
  (recipient   principal)
  (note        (string-ascii 512))
)
```

Transfers ownership of a numbered copy to another principal. The caller must be the current owner. Self-transfers are rejected. Every successful transfer is appended to the immutable provenance history with block height and the supplied note.

| Parameter | Type | Description |
|-----------|------|-------------|
| `book-id` | `uint` | ID of the book |
| `copy-number` | `uint` | Copy number to transfer |
| `recipient` | `principal` | New owner |
| `note` | `string-ascii 512` | Provenance note to record with this transfer |

**Returns:** `(ok true)`

**Errors:** `ERR-COPY-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-TRANSFER-TO-SELF`

---

### Admin

#### `admin-update-copy-condition`

```
(admin-update-copy-condition
  (book-id         uint)
  (copy-number     uint)
  (condition       (string-ascii 32))
  (provenance-note (string-ascii 512))
)
```

Allows the contract owner to correct the physical condition rating or provenance note on a copy — for example, after a formal inspection or grading report. This does not add a transfer history entry.

| Parameter | Type | Description |
|-----------|------|-------------|
| `book-id` | `uint` | ID of the book |
| `copy-number` | `uint` | Copy number to update |
| `condition` | `string-ascii 32` | Updated condition description |
| `provenance-note` | `string-ascii 512` | Updated provenance note |

**Returns:** `(ok true)`

**Errors:** `ERR-COPY-NOT-FOUND`, `ERR-NOT-AUTHORIZED`

---

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-protocol-stats` | — | `{ total-books, total-copies, total-transfers, next-book-id, next-publisher-id }` | Global protocol counters |
| `get-publisher` | `pub-id uint` | `(optional publisher)` | Publisher record by ID |
| `get-publisher-by-address` | `addr principal` | `(optional publisher)` | Full publisher record for a given address |
| `get-publisher-id-for-address` | `addr principal` | `(optional { publisher-id })` | Publisher ID lookup for a given address |
| `get-book` | `book-id uint` | `(optional book)` | Full book record by ID |
| `get-book-by-isbn` | `isbn string-ascii 20` | `(optional book)` | Full book record by ISBN |
| `get-book-id-for-isbn` | `isbn string-ascii 20` | `(optional { book-id })` | Book ID lookup by ISBN |
| `get-copies-minted-for-book` | `book-id uint` | `uint` | Number of copies minted so far |
| `get-remaining-copies` | `book-id uint` | `uint` | Copies still available to mint |
| `get-copy` | `book-id uint, copy-number uint` | `(optional copy)` | Full copy record |
| `is-copy-authenticated` | `book-id uint, copy-number uint` | `bool` | Whether a copy holds active authentication |
| `get-copy-owner` | `book-id uint, copy-number uint` | `(optional principal)` | Current owner of a copy |
| `does-own-copy` | `owner principal, book-id uint, copy-number uint` | `bool` | Ownership check for a specific copy |
| `get-transfer-record` | `book-id uint, copy-number uint, transfer-index uint` | `(optional transfer)` | A single provenance history entry |
| `get-total-transfers-for-copy` | `book-id uint, copy-number uint` | `uint` | Total number of transfers recorded for a copy |
| `is-registered-authenticator` | `addr principal` | `bool` | Whether a principal is an active authenticator |
| `get-authenticator-info` | `addr principal` | `(optional { added-at, added-by })` | Authenticator registration details |

---

## Error Reference

| Code | Constant | Description |
|------|----------|-------------|
| `u100` | `ERR-NOT-AUTHORIZED` | Caller lacks permission for the operation |
| `u101` | `ERR-BOOK-NOT-FOUND` | No book registered with the given ID |
| `u102` | `ERR-BOOK-ALREADY-EXISTS` | ISBN is already registered |
| `u103` | `ERR-INVALID-EDITION` | Edition number must be >= 1 |
| `u104` | `ERR-INVALID-PRINT-RUN` | Print run must be between 1 and 1,000,000 |
| `u105` | `ERR-NOT-OWNER` | Caller is not the current copy owner |
| `u106` | `ERR-PUBLISHER-NOT-FOUND` | No publisher found for the given ID |
| `u107` | `ERR-PUBLISHER-EXISTS` | Caller is already registered as a publisher |
| `u108` | `ERR-PUBLISHER-SUSPENDED` | Publisher account is suspended |
| `u109` | `ERR-INVALID-COPY-NUMBER` | Copy number is outside the declared print run |
| `u110` | `ERR-COPY-NOT-FOUND` | No copy found for the given book/copy-number pair |
| `u111` | `ERR-COPY-ALREADY-MINTED` | This copy number has already been minted |
| `u112` | `ERR-TRANSFER-TO-SELF` | Sender and recipient are the same principal |
| `u113` | `ERR-INVALID-TITLE` | Title must not be empty |
| `u114` | `ERR-INVALID-ISBN` | ISBN must not be empty |
| `u115` | `ERR-BOOK-SEALED` | Book is sealed; no further minting is allowed |
| `u116` | `ERR-INVALID-PARAMS` | One or more parameters failed validation |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) >= 18
- [Clarinet](https://github.com/hirosystems/clarinet) >= 2.0

### Install Clarinet

```bash
# macOS
brew install clarinet

# or via cargo
cargo install clarinet
```

### Clone and initialise

```bash
git clone https://github.com/your-org/codex.git
cd codex
clarinet check
```

`clarinet check` compiles all Clarity contracts and reports any syntax or type errors.

---

## Testing

Clarinet ships with an integrated test runner based on Deno and TypeScript.

```bash
# Run all tests
clarinet test

# Run a specific test file
clarinet test tests/codex_test.ts

# Open the interactive REPL with the contract pre-loaded
clarinet console
```

### Example REPL session

```clarity
;; Register as a publisher
(contract-call? .codex register-publisher "Aldus Press")

;; Register a book
(contract-call? .codex register-book
  "De Aetna"
  "Pietro Bembo"
  "978-0-000000-00-0"
  u1
  u100
  u1495
  "Incunabula"
  "ipfs://bafybeig..."
)

;; Query the book
(contract-call? .codex get-book u1)
```

---

## Deployment

### Testnet

1. Configure your testnet account in `Clarinet.toml` and export your mnemonic:

   ```bash
   export MNEMONIC="your twenty four word mnemonic phrase here"
   ```

2. Deploy using the Stacks CLI or Hiro Platform:

   ```bash
   clarinet deployments apply --testnet
   ```

3. Verify the deployment by querying the contract on the [Stacks Explorer (testnet)](https://explorer.hiro.so/?chain=testnet).

### Mainnet

1. Ensure your deploying wallet holds sufficient STX to cover deployment fees.

2. Review and audit the contract thoroughly before proceeding.

3. Deploy:

   ```bash
   clarinet deployments apply --mainnet
   ```

4. After deployment, call `add-authenticator` to designate at least one trusted authenticator before onboarding publishers.

5. Publishers must call `register-publisher` before registering any books.

---

## Roles and Permissions

| Role | How Assigned | Capabilities |
|------|-------------|--------------|
| Contract Owner | Set at deployment (`tx-sender`) | Activate/suspend publishers, add/remove authenticators, admin copy condition updates |
| Publisher | Self-registration via `register-publisher` | Register books, mint copies, seal books, update metadata URIs |
| Authenticator | Granted by contract owner | Certify and revoke authentication on any copy |
| Copy Owner | Assigned at mint or via transfer | Transfer copies to other principals |

---

## Data Model

### Publisher

```
{
  name:            string-ascii 128,
  address:         principal,
  registered-at:   uint,         -- Stacks block height
  is-active:       bool,
  books-published: uint
}
```

### Book

```
{
  title:          string-ascii 128,
  authors:        string-ascii 256,
  isbn:           string-ascii 20,
  publisher-id:   uint,
  edition:        uint,
  print-run:      uint,
  year-published: uint,
  genre:          string-ascii 64,
  metadata-uri:   string-ascii 256,
  registered-at:  uint,
  is-sealed:      bool
}
```

### Book Copy

```
{
  owner:            principal,
  minted-at:        uint,
  minted-by:        principal,
  condition:        string-ascii 32,
  provenance-note:  string-ascii 512,
  transfer-count:   uint,
  is-authenticated: bool,
  authenticated-at: uint,
  authenticated-by: principal
}
```

### Transfer History Entry

```
{
  from:  principal,
  to:    principal,
  block: uint,       -- Stacks block height at time of transfer
  note:  string-ascii 512
}
```

---

## License

This project is released under the MIT License. See [LICENSE](LICENSE) for details.
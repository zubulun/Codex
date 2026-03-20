;; title: Codex
;; version: 1.0.0
;; summary: Rare book authentication and publishing verification
;; description: Edition, print run, and ownership history preserved on-chain

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-BOOK-NOT-FOUND          (err u101))
(define-constant ERR-BOOK-ALREADY-EXISTS     (err u102))
(define-constant ERR-INVALID-EDITION         (err u103))
(define-constant ERR-INVALID-PRINT-RUN       (err u104))
(define-constant ERR-NOT-OWNER               (err u105))
(define-constant ERR-PUBLISHER-NOT-FOUND     (err u106))
(define-constant ERR-PUBLISHER-EXISTS        (err u107))
(define-constant ERR-PUBLISHER-SUSPENDED     (err u108))
(define-constant ERR-INVALID-COPY-NUMBER     (err u109))
(define-constant ERR-COPY-NOT-FOUND          (err u110))
(define-constant ERR-COPY-ALREADY-MINTED     (err u111))
(define-constant ERR-TRANSFER-TO-SELF        (err u112))
(define-constant ERR-INVALID-TITLE           (err u113))
(define-constant ERR-INVALID-ISBN            (err u114))
(define-constant ERR-BOOK-SEALED             (err u115))
(define-constant ERR-INVALID-PARAMS          (err u116))

;; Limits
(define-constant MAX-PRINT-RUN u1000000)

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var next-book-id        uint u1)
(define-data-var next-publisher-id   uint u1)
(define-data-var total-books-registered  uint u0)
(define-data-var total-copies-minted     uint u0)
(define-data-var total-transfers         uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Publisher registry: publisher-id -> publisher details
(define-map publishers
  { publisher-id: uint }
  {
    name:            (string-ascii 128),
    address:         principal,
    registered-at:   uint,
    is-active:       bool,
    books-published: uint
  }
)

;; Index: principal -> publisher-id
(define-map publisher-by-address
  { address: principal }
  { publisher-id: uint }
)

;; Book registry: book-id -> book details
(define-map books
  { book-id: uint }
  {
    title:          (string-ascii 128),
    authors:        (string-ascii 256),
    isbn:           (string-ascii 20),
    publisher-id:   uint,
    edition:        uint,
    print-run:      uint,
    year-published: uint,
    genre:          (string-ascii 64),
    metadata-uri:   (string-ascii 256),
    registered-at:  uint,
    is-sealed:      bool
  }
)

;; Index: isbn -> book-id
(define-map book-by-isbn
  { isbn: (string-ascii 20) }
  { book-id: uint }
)

;; Individual copy: (book-id, copy-number) -> copy details
(define-map book-copies
  { book-id: uint, copy-number: uint }
  {
    owner:            principal,
    minted-at:        uint,
    minted-by:        principal,
    condition:        (string-ascii 32),
    provenance-note:  (string-ascii 512),
    transfer-count:   uint,
    is-authenticated: bool,
    authenticated-at: uint,
    authenticated-by: principal
  }
)

;; Count of copies minted per book
(define-map copies-minted-count
  { book-id: uint }
  { count: uint }
)

;; Ownership index: (owner, book-id, copy-number) -> bool
(define-map ownership-index
  { owner: principal, book-id: uint, copy-number: uint }
  { owns: bool }
)

;; Transfer history: (book-id, copy-number, transfer-index) -> record
(define-map transfer-history
  { book-id: uint, copy-number: uint, transfer-index: uint }
  {
    from:  principal,
    to:    principal,
    block: uint,
    note:  (string-ascii 512)
  }
)

;; Per-copy transfer count (used as history index)
(define-map copy-transfer-count
  { book-id: uint, copy-number: uint }
  { count: uint }
)

;; Authenticators: principals authorised to certify copies
(define-map authenticators
  { address: principal }
  { added-at: uint, added-by: principal }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-authenticator (addr principal))
  (is-some (map-get? authenticators { address: addr }))
)

(define-private (publisher-exists (pub-id uint))
  (is-some (map-get? publishers { publisher-id: pub-id }))
)

(define-private (get-publisher-id-for-sender)
  (map-get? publisher-by-address { address: tx-sender })
)

(define-private (book-exists (book-id uint))
  (is-some (map-get? books { book-id: book-id }))
)

(define-private (get-copies-minted (book-id uint))
  (default-to u0
    (get count (map-get? copies-minted-count { book-id: book-id }))
  )
)

(define-private (get-copy-transfer-count (book-id uint) (copy-number uint))
  (default-to u0
    (get count (map-get? copy-transfer-count { book-id: book-id, copy-number: copy-number }))
  )
)

;; Append a transfer record and increment the global transfer counter.
(define-private (record-transfer
    (book-id     uint)
    (copy-number uint)
    (from        principal)
    (to          principal)
    (note        (string-ascii 512))
  )
  (let
    (
      (idx (get-copy-transfer-count book-id copy-number))
    )
    (map-set transfer-history
      { book-id: book-id, copy-number: copy-number, transfer-index: idx }
      { from: from, to: to, block: stacks-block-height, note: note }
    )
    (map-set copy-transfer-count
      { book-id: book-id, copy-number: copy-number }
      { count: (+ idx u1) }
    )
    (var-set total-transfers (+ (var-get total-transfers) u1))
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - PUBLISHER MANAGEMENT
;; ============================================================

;; Register the calling principal as a publisher.
(define-public (register-publisher (name (string-ascii 128)))
  (let
    (
      (existing (map-get? publisher-by-address { address: tx-sender }))
      (pub-id   (var-get next-publisher-id))
    )
    (asserts! (is-none existing)       ERR-PUBLISHER-EXISTS)
    (asserts! (> (len name) u0)        ERR-INVALID-PARAMS)
    (map-set publishers
      { publisher-id: pub-id }
      {
        name:            name,
        address:         tx-sender,
        registered-at:   stacks-block-height,
        is-active:       true,
        books-published: u0
      }
    )
    (map-set publisher-by-address
      { address: tx-sender }
      { publisher-id: pub-id }
    )
    (var-set next-publisher-id (+ pub-id u1))
    (ok pub-id)
  )
)

;; Contract owner can activate or suspend a publisher.
(define-public (set-publisher-status (pub-id uint) (active bool))
  (begin
    (asserts! (is-contract-owner)           ERR-NOT-AUTHORIZED)
    (asserts! (publisher-exists pub-id)     ERR-PUBLISHER-NOT-FOUND)
    (let
      (
        (pub (unwrap! (map-get? publishers { publisher-id: pub-id }) ERR-PUBLISHER-NOT-FOUND))
      )
      (map-set publishers
        { publisher-id: pub-id }
        (merge pub { is-active: active })
      )
      (ok active)
    )
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - AUTHENTICATOR MANAGEMENT
;; ============================================================

;; Contract owner adds a trusted authenticator.
(define-public (add-authenticator (addr principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (map-set authenticators
      { address: addr }
      { added-at: stacks-block-height, added-by: tx-sender }
    )
    (ok true)
  )
)

;; Contract owner removes an authenticator.
(define-public (remove-authenticator (addr principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (map-delete authenticators { address: addr })
    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - BOOK REGISTRATION
;; ============================================================

;; Register a new book edition. Caller must be an active publisher.
(define-public (register-book
    (title          (string-ascii 128))
    (authors        (string-ascii 256))
    (isbn           (string-ascii 20))
    (edition        uint)
    (print-run      uint)
    (year-published uint)
    (genre          (string-ascii 64))
    (metadata-uri   (string-ascii 256))
  )
  (let
    (
      (pub-entry (unwrap! (get-publisher-id-for-sender) ERR-NOT-AUTHORIZED))
      (pub-id    (get publisher-id pub-entry))
      (pub       (unwrap! (map-get? publishers { publisher-id: pub-id }) ERR-PUBLISHER-NOT-FOUND))
      (book-id   (var-get next-book-id))
    )
    (asserts! (get is-active pub)                                          ERR-PUBLISHER-SUSPENDED)
    (asserts! (> (len title) u0)                                           ERR-INVALID-TITLE)
    (asserts! (> (len isbn) u0)                                            ERR-INVALID-ISBN)
    (asserts! (>= edition u1)                                              ERR-INVALID-EDITION)
    (asserts! (and (>= print-run u1) (<= print-run MAX-PRINT-RUN))        ERR-INVALID-PRINT-RUN)
    (asserts! (is-none (map-get? book-by-isbn { isbn: isbn }))            ERR-BOOK-ALREADY-EXISTS)
    (map-set books
      { book-id: book-id }
      {
        title:          title,
        authors:        authors,
        isbn:           isbn,
        publisher-id:   pub-id,
        edition:        edition,
        print-run:      print-run,
        year-published: year-published,
        genre:          genre,
        metadata-uri:   metadata-uri,
        registered-at:  stacks-block-height,
        is-sealed:      false
      }
    )
    (map-set book-by-isbn   { isbn: isbn }   { book-id: book-id })
    (map-set copies-minted-count { book-id: book-id } { count: u0 })
    (map-set publishers
      { publisher-id: pub-id }
      (merge pub { books-published: (+ (get books-published pub) u1) })
    )
    (var-set next-book-id            (+ book-id u1))
    (var-set total-books-registered  (+ (var-get total-books-registered) u1))
    (ok book-id)
  )
)

;; Seal a book - prevents any further copy minting.
;; Only the registering publisher may seal their book.
(define-public (seal-book (book-id uint))
  (let
    (
      (book      (unwrap! (map-get? books { book-id: book-id }) ERR-BOOK-NOT-FOUND))
      (pub-entry (unwrap! (get-publisher-id-for-sender) ERR-NOT-AUTHORIZED))
      (pub-id    (get publisher-id pub-entry))
    )
    (asserts! (is-eq (get publisher-id book) pub-id) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-sealed book))              ERR-BOOK-SEALED)
    (map-set books
      { book-id: book-id }
      (merge book { is-sealed: true })
    )
    (ok true)
  )
)

;; Update the off-chain metadata URI (e.g. IPFS / Arweave pointer).
;; Only the registering publisher may update.
(define-public (update-metadata-uri (book-id uint) (new-uri (string-ascii 256)))
  (let
    (
      (book      (unwrap! (map-get? books { book-id: book-id }) ERR-BOOK-NOT-FOUND))
      (pub-entry (unwrap! (get-publisher-id-for-sender) ERR-NOT-AUTHORIZED))
      (pub-id    (get publisher-id pub-entry))
    )
    (asserts! (is-eq (get publisher-id book) pub-id) ERR-NOT-AUTHORIZED)
    (asserts! (> (len new-uri) u0)                    ERR-INVALID-PARAMS)
    (map-set books
      { book-id: book-id }
      (merge book { metadata-uri: new-uri })
    )
    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - COPY MINTING
;; ============================================================

;; Mint a specific numbered copy of a book to a recipient.
;; Only the book's registering publisher may mint.
;; copy-number must be in [1, print-run] and not yet minted.
(define-public (mint-copy
    (book-id         uint)
    (copy-number     uint)
    (recipient       principal)
    (condition       (string-ascii 32))
    (provenance-note (string-ascii 512))
  )
  (let
    (
      (book      (unwrap! (map-get? books { book-id: book-id }) ERR-BOOK-NOT-FOUND))
      (pub-entry (unwrap! (get-publisher-id-for-sender) ERR-NOT-AUTHORIZED))
      (pub-id    (get publisher-id pub-entry))
      (pub       (unwrap! (map-get? publishers { publisher-id: pub-id }) ERR-PUBLISHER-NOT-FOUND))
      (minted    (get-copies-minted book-id))
    )
    (asserts! (is-eq (get publisher-id book) pub-id)                                         ERR-NOT-AUTHORIZED)
    (asserts! (get is-active pub)                                                             ERR-PUBLISHER-SUSPENDED)
    (asserts! (not (get is-sealed book))                                                      ERR-BOOK-SEALED)
    (asserts! (and (>= copy-number u1) (<= copy-number (get print-run book)))                ERR-INVALID-COPY-NUMBER)
    (asserts! (is-none (map-get? book-copies { book-id: book-id, copy-number: copy-number })) ERR-COPY-ALREADY-MINTED)
    (map-set book-copies
      { book-id: book-id, copy-number: copy-number }
      {
        owner:            recipient,
        minted-at:        stacks-block-height,
        minted-by:        tx-sender,
        condition:        condition,
        provenance-note:  provenance-note,
        transfer-count:   u0,
        is-authenticated: false,
        authenticated-at: u0,
        authenticated-by: tx-sender
      }
    )
    (map-set ownership-index
      { owner: recipient, book-id: book-id, copy-number: copy-number }
      { owns: true }
    )
    (map-set copies-minted-count { book-id: book-id } { count: (+ minted u1) })
    (var-set total-copies-minted (+ (var-get total-copies-minted) u1))
    ;; Log initial mint as the first provenance entry
    (record-transfer book-id copy-number CONTRACT-OWNER recipient provenance-note)
    (ok copy-number)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - AUTHENTICATION
;; ============================================================

;; A registered authenticator certifies a copy as genuine.
(define-public (authenticate-copy (book-id uint) (copy-number uint))
  (let
    (
      (copy (unwrap! (map-get? book-copies { book-id: book-id, copy-number: copy-number }) ERR-COPY-NOT-FOUND))
    )
    (asserts! (is-authenticator tx-sender) ERR-NOT-AUTHORIZED)
    (map-set book-copies
      { book-id: book-id, copy-number: copy-number }
      (merge copy
        {
          is-authenticated: true,
          authenticated-at: stacks-block-height,
          authenticated-by: tx-sender
        }
      )
    )
    (ok true)
  )
)

;; An authenticator or the contract owner revokes authentication.
(define-public (revoke-authentication (book-id uint) (copy-number uint))
  (let
    (
      (copy (unwrap! (map-get? book-copies { book-id: book-id, copy-number: copy-number }) ERR-COPY-NOT-FOUND))
    )
    (asserts! (or (is-authenticator tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (map-set book-copies
      { book-id: book-id, copy-number: copy-number }
      (merge copy
        {
          is-authenticated: false,
          authenticated-at: u0
        }
      )
    )
    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - OWNERSHIP TRANSFER
;; ============================================================

;; Current owner transfers a copy to another principal.
;; An optional provenance note is appended to the history.
(define-public (transfer-copy
    (book-id     uint)
    (copy-number uint)
    (recipient   principal)
    (note        (string-ascii 512))
  )
  (let
    (
      (copy (unwrap! (map-get? book-copies { book-id: book-id, copy-number: copy-number }) ERR-COPY-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get owner copy))  ERR-NOT-OWNER)
    (asserts! (not (is-eq tx-sender recipient))   ERR-TRANSFER-TO-SELF)
    (map-set book-copies
      { book-id: book-id, copy-number: copy-number }
      (merge copy
        {
          owner:          recipient,
          transfer-count: (+ (get transfer-count copy) u1)
        }
      )
    )
    (map-set ownership-index
      { owner: tx-sender, book-id: book-id, copy-number: copy-number }
      { owns: false }
    )
    (map-set ownership-index
      { owner: recipient, book-id: book-id, copy-number: copy-number }
      { owns: true }
    )
    (record-transfer book-id copy-number tx-sender recipient note)
    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - ADMIN
;; ============================================================

;; Contract owner may correct the physical condition or provenance note
;; on a copy (e.g. after a formal inspection report).
(define-public (admin-update-copy-condition
    (book-id         uint)
    (copy-number     uint)
    (condition       (string-ascii 32))
    (provenance-note (string-ascii 512))
  )
  (let
    (
      (copy (unwrap! (map-get? book-copies { book-id: book-id, copy-number: copy-number }) ERR-COPY-NOT-FOUND))
    )
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (map-set book-copies
      { book-id: book-id, copy-number: copy-number }
      (merge copy { condition: condition, provenance-note: provenance-note })
    )
    (ok true)
  )
)

;; ============================================================
;; READ ONLY FUNCTIONS
;; ============================================================

;; -- Protocol-level stats --

(define-read-only (get-protocol-stats)
  {
    total-books:        (var-get total-books-registered),
    total-copies:       (var-get total-copies-minted),
    total-transfers:    (var-get total-transfers),
    next-book-id:       (var-get next-book-id),
    next-publisher-id:  (var-get next-publisher-id)
  }
)

;; -- Publisher queries --

(define-read-only (get-publisher (pub-id uint))
  (map-get? publishers { publisher-id: pub-id })
)

(define-read-only (get-publisher-by-address (addr principal))
  (match (map-get? publisher-by-address { address: addr })
    entry (map-get? publishers { publisher-id: (get publisher-id entry) })
    none
  )
)

(define-read-only (get-publisher-id-for-address (addr principal))
  (map-get? publisher-by-address { address: addr })
)

;; -- Book queries --

(define-read-only (get-book (book-id uint))
  (map-get? books { book-id: book-id })
)

(define-read-only (get-book-by-isbn (isbn (string-ascii 20)))
  (match (map-get? book-by-isbn { isbn: isbn })
    entry (map-get? books { book-id: (get book-id entry) })
    none
  )
)

(define-read-only (get-book-id-for-isbn (isbn (string-ascii 20)))
  (map-get? book-by-isbn { isbn: isbn })
)

(define-read-only (get-copies-minted-for-book (book-id uint))
  (get-copies-minted book-id)
)

(define-read-only (get-remaining-copies (book-id uint))
  (match (map-get? books { book-id: book-id })
    book (- (get print-run book) (get-copies-minted book-id))
    u0
  )
)

;; -- Copy queries --

(define-read-only (get-copy (book-id uint) (copy-number uint))
  (map-get? book-copies { book-id: book-id, copy-number: copy-number })
)

(define-read-only (is-copy-authenticated (book-id uint) (copy-number uint))
  (match (map-get? book-copies { book-id: book-id, copy-number: copy-number })
    copy (get is-authenticated copy)
    false
  )
)

(define-read-only (get-copy-owner (book-id uint) (copy-number uint))
  (match (map-get? book-copies { book-id: book-id, copy-number: copy-number })
    copy (some (get owner copy))
    none
  )
)

(define-read-only (does-own-copy (owner principal) (book-id uint) (copy-number uint))
  (default-to false
    (get owns (map-get? ownership-index { owner: owner, book-id: book-id, copy-number: copy-number }))
  )
)

;; -- Transfer history queries --

(define-read-only (get-transfer-record (book-id uint) (copy-number uint) (transfer-index uint))
  (map-get? transfer-history { book-id: book-id, copy-number: copy-number, transfer-index: transfer-index })
)

(define-read-only (get-total-transfers-for-copy (book-id uint) (copy-number uint))
  (get-copy-transfer-count book-id copy-number)
)

;; -- Authenticator queries --

(define-read-only (is-registered-authenticator (addr principal))
  (is-authenticator addr)
)

(define-read-only (get-authenticator-info (addr principal))
  (map-get? authenticators { address: addr })
)

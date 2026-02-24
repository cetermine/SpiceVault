;; SpiceVault - Mint-and-verify protocol for spice batch authenticity
;; Anti-counterfeit origin proofs anchored on-chain at the source.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-OWNER (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-BATCH-NOT-FOUND (err u102))
(define-constant ERR-BATCH-ALREADY-EXISTS (err u103))
(define-constant ERR-BATCH-ALREADY-VERIFIED (err u104))
(define-constant ERR-BATCH-REVOKED (err u105))
(define-constant ERR-INVALID-PARAMS (err u106))
(define-constant ERR-PRODUCER-NOT-REGISTERED (err u107))
(define-constant ERR-PRODUCER-ALREADY-REGISTERED (err u108))
(define-constant ERR-VERIFIER-NOT-REGISTERED (err u109))
(define-constant ERR-VERIFIER-ALREADY-REGISTERED (err u110))
(define-constant ERR-NOT-BATCH-OWNER (err u111))
(define-constant ERR-TRANSFER-FAILED (err u112))
(define-constant ERR-BATCH-NOT-VERIFIED (err u113))

;; Spice types
(define-constant SPICE-TYPE-SAFFRON u1)
(define-constant SPICE-TYPE-VANILLA u2)
(define-constant SPICE-TYPE-CARDAMOM u3)
(define-constant SPICE-TYPE-TURMERIC u4)
(define-constant SPICE-TYPE-PEPPER u5)
(define-constant SPICE-TYPE-CINNAMON u6)
(define-constant SPICE-TYPE-CLOVE u7)
(define-constant SPICE-TYPE-OTHER u99)

;; Batch statuses
(define-constant STATUS-PENDING u0)
(define-constant STATUS-VERIFIED u1)
(define-constant STATUS-REVOKED u2)

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var next-batch-id uint u1)
(define-data-var total-batches uint u0)
(define-data-var total-verified uint u0)
(define-data-var total-revoked uint u0)
(define-data-var protocol-fee uint u1000000) ;; 1 STX in microSTX
(define-data-var fee-recipient principal CONTRACT-OWNER)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Registered spice producers
(define-map producers
  principal
  {
    name: (string-ascii 64),
    country: (string-ascii 32),
    region: (string-ascii 64),
    registered-at: uint,
    active: bool,
    batch-count: uint
  }
)

;; Registered verifiers (third-party auditors)
(define-map verifiers
  principal
  {
    name: (string-ascii 64),
    organization: (string-ascii 64),
    registered-at: uint,
    active: bool,
    verified-count: uint
  }
)

;; Core batch registry - each spice batch gets a unique on-chain proof
(define-map batches
  uint  ;; batch-id
  {
    producer: principal,
    spice-type: uint,
    variety: (string-ascii 64),
    harvest-year: uint,
    harvest-season: (string-ascii 16),   ;; e.g. "spring", "autumn"
    origin-country: (string-ascii 32),
    origin-region: (string-ascii 64),
    weight-grams: uint,
    lot-code: (string-ascii 32),
    ipfs-hash: (string-ascii 64),        ;; off-chain lab report / certificate
    status: uint,
    minted-at: uint,
    minted-block: uint,
    owner: principal
  }
)

;; Batch verifications - who verified each batch and when
(define-map batch-verifications
  uint  ;; batch-id
  {
    verifier: principal,
    verified-at: uint,
    verified-block: uint,
    notes: (string-ascii 256),
    grade: (string-ascii 8)             ;; e.g. "A+", "A", "B"
  }
)

;; Batch transfer history count
(define-map batch-transfer-count
  uint
  uint
)

;; Track batches owned by each principal
(define-map owner-batch-index
  { owner: principal, index: uint }
  uint  ;; batch-id
)

(define-map owner-batch-count
  principal
  uint
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-registered-producer (addr principal))
  (match (map-get? producers addr)
    prod (get active prod)
    false
  )
)

(define-private (is-registered-verifier (addr principal))
  (match (map-get? verifiers addr)
    verif (get active verif)
    false
  )
)

(define-private (batch-exists (batch-id uint))
  (is-some (map-get? batches batch-id))
)

(define-private (get-owner-count (addr principal))
  (default-to u0 (map-get? owner-batch-count addr))
)

(define-private (record-ownership (addr principal) (batch-id uint))
  (let ((idx (get-owner-count addr)))
    (map-set owner-batch-index { owner: addr, index: idx } batch-id)
    (map-set owner-batch-count addr (+ idx u1))
  )
)

(define-private (increment-transfer-count (batch-id uint))
  (let ((current (default-to u0 (map-get? batch-transfer-count batch-id))))
    (map-set batch-transfer-count batch-id (+ current u1))
  )
)

(define-private (valid-spice-type (t uint))
  (or
    (is-eq t SPICE-TYPE-SAFFRON)
    (is-eq t SPICE-TYPE-VANILLA)
    (is-eq t SPICE-TYPE-CARDAMOM)
    (is-eq t SPICE-TYPE-TURMERIC)
    (is-eq t SPICE-TYPE-PEPPER)
    (is-eq t SPICE-TYPE-CINNAMON)
    (is-eq t SPICE-TYPE-CLOVE)
    (is-eq t SPICE-TYPE-OTHER)
  )
)

;; ============================================================
;; ADMIN FUNCTIONS
;; ============================================================

;; Update protocol fee
(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (var-set protocol-fee new-fee)
    (ok true)
  )
)

;; Update fee recipient
(define-public (set-fee-recipient (new-recipient principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (var-set fee-recipient new-recipient)
    (ok true)
  )
)

;; ============================================================
;; PRODUCER MANAGEMENT
;; ============================================================

;; Register a new spice producer (owner-gated for KYC purposes)
(define-public (register-producer
    (addr principal)
    (name (string-ascii 64))
    (country (string-ascii 32))
    (region (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (is-none (map-get? producers addr)) ERR-PRODUCER-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAMS)
    (asserts! (> (len country) u0) ERR-INVALID-PARAMS)
    (map-set producers addr {
      name: name,
      country: country,
      region: region,
      registered-at: stacks-block-height,
      active: true,
      batch-count: u0
    })
    (ok true)
  )
)

;; Deactivate a producer
(define-public (deactivate-producer (addr principal))
  (let ((prod (unwrap! (map-get? producers addr) ERR-PRODUCER-NOT-REGISTERED)))
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (map-set producers addr (merge prod { active: false }))
    (ok true)
  )
)

;; Reactivate a producer
(define-public (reactivate-producer (addr principal))
  (let ((prod (unwrap! (map-get? producers addr) ERR-PRODUCER-NOT-REGISTERED)))
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (map-set producers addr (merge prod { active: true }))
    (ok true)
  )
)

;; ============================================================
;; VERIFIER MANAGEMENT
;; ============================================================

;; Register a third-party verifier
(define-public (register-verifier
    (addr principal)
    (name (string-ascii 64))
    (organization (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (is-none (map-get? verifiers addr)) ERR-VERIFIER-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAMS)
    (map-set verifiers addr {
      name: name,
      organization: organization,
      registered-at: stacks-block-height,
      active: true,
      verified-count: u0
    })
    (ok true)
  )
)

;; Deactivate a verifier
(define-public (deactivate-verifier (addr principal))
  (let ((verif (unwrap! (map-get? verifiers addr) ERR-VERIFIER-NOT-REGISTERED)))
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (map-set verifiers addr (merge verif { active: false }))
    (ok true)
  )
)

;; ============================================================
;; BATCH MINTING
;; ============================================================

;; Mint a new spice batch proof - callable only by registered producers
(define-public (mint-batch
    (spice-type uint)
    (variety (string-ascii 64))
    (harvest-year uint)
    (harvest-season (string-ascii 16))
    (origin-country (string-ascii 32))
    (origin-region (string-ascii 64))
    (weight-grams uint)
    (lot-code (string-ascii 32))
    (ipfs-hash (string-ascii 64)))
  (let (
    (batch-id (var-get next-batch-id))
    (prod (unwrap! (map-get? producers tx-sender) ERR-PRODUCER-NOT-REGISTERED))
    (fee (var-get protocol-fee))
  )
    (asserts! (is-registered-producer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (valid-spice-type spice-type) ERR-INVALID-PARAMS)
    (asserts! (> (len variety) u0) ERR-INVALID-PARAMS)
    (asserts! (> harvest-year u0) ERR-INVALID-PARAMS)
    (asserts! (> weight-grams u0) ERR-INVALID-PARAMS)
    (asserts! (> (len lot-code) u0) ERR-INVALID-PARAMS)

    ;; Collect protocol fee
    (try! (stx-transfer? fee tx-sender (var-get fee-recipient)))

    ;; Store the batch record
    (map-set batches batch-id {
      producer: tx-sender,
      spice-type: spice-type,
      variety: variety,
      harvest-year: harvest-year,
      harvest-season: harvest-season,
      origin-country: origin-country,
      origin-region: origin-region,
      weight-grams: weight-grams,
      lot-code: lot-code,
      ipfs-hash: ipfs-hash,
      status: STATUS-PENDING,
      minted-at: stacks-block-height,
      minted-block: stacks-block-height,
      owner: tx-sender
    })

    ;; Update producer batch count
    (map-set producers tx-sender (merge prod {
      batch-count: (+ (get batch-count prod) u1)
    }))

    ;; Track ownership index
    (record-ownership tx-sender batch-id)
    (map-set batch-transfer-count batch-id u0)

    ;; Advance counters
    (var-set next-batch-id (+ batch-id u1))
    (var-set total-batches (+ (var-get total-batches) u1))

    (print {
      event: "batch-minted",
      batch-id: batch-id,
      producer: tx-sender,
      spice-type: spice-type,
      lot-code: lot-code,
      block: stacks-block-height
    })

    (ok batch-id)
  )
)

;; ============================================================
;; BATCH VERIFICATION
;; ============================================================

;; Verify a pending batch - callable only by registered verifiers
(define-public (verify-batch
    (batch-id uint)
    (grade (string-ascii 8))
    (notes (string-ascii 256)))
  (let (
    (batch (unwrap! (map-get? batches batch-id) ERR-BATCH-NOT-FOUND))
    (verif (unwrap! (map-get? verifiers tx-sender) ERR-VERIFIER-NOT-REGISTERED))
  )
    (asserts! (is-registered-verifier tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status batch) STATUS-PENDING) ERR-BATCH-ALREADY-VERIFIED)
    (asserts! (> (len grade) u0) ERR-INVALID-PARAMS)

    ;; Update batch status to verified
    (map-set batches batch-id (merge batch { status: STATUS-VERIFIED }))

    ;; Record the verification details
    (map-set batch-verifications batch-id {
      verifier: tx-sender,
      verified-at: stacks-block-height,
      verified-block: stacks-block-height,
      notes: notes,
      grade: grade
    })

    ;; Update verifier stats
    (map-set verifiers tx-sender (merge verif {
      verified-count: (+ (get verified-count verif) u1)
    }))

    (var-set total-verified (+ (var-get total-verified) u1))

    (print {
      event: "batch-verified",
      batch-id: batch-id,
      verifier: tx-sender,
      grade: grade,
      block: stacks-block-height
    })

    (ok true)
  )
)

;; Revoke a batch (producer or contract admin can revoke)
(define-public (revoke-batch (batch-id uint) (reason (string-ascii 128)))
  (let ((batch (unwrap! (map-get? batches batch-id) ERR-BATCH-NOT-FOUND)))
    (asserts!
      (or (is-contract-owner) (is-eq tx-sender (get producer batch)))
      ERR-NOT-AUTHORIZED
    )
    (asserts! (not (is-eq (get status batch) STATUS-REVOKED)) ERR-BATCH-REVOKED)

    (map-set batches batch-id (merge batch { status: STATUS-REVOKED }))
    (var-set total-revoked (+ (var-get total-revoked) u1))

    (print {
      event: "batch-revoked",
      batch-id: batch-id,
      revoked-by: tx-sender,
      reason: reason,
      block: stacks-block-height
    })

    (ok true)
  )
)

;; ============================================================
;; BATCH TRANSFER (CUSTODY CHAIN)
;; ============================================================

;; Transfer ownership of a verified batch (e.g. producer -> distributor -> retailer)
(define-public (transfer-batch (batch-id uint) (recipient principal))
  (let ((batch (unwrap! (map-get? batches batch-id) ERR-BATCH-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get owner batch)) ERR-NOT-BATCH-OWNER)
    (asserts! (is-eq (get status batch) STATUS-VERIFIED) ERR-BATCH-NOT-VERIFIED)
    (asserts! (not (is-eq recipient tx-sender)) ERR-INVALID-PARAMS)

    ;; Update the owner
    (map-set batches batch-id (merge batch { owner: recipient }))

    ;; Track new ownership in index
    (record-ownership recipient batch-id)
    (increment-transfer-count batch-id)

    (print {
      event: "batch-transferred",
      batch-id: batch-id,
      from: tx-sender,
      to: recipient,
      block: stacks-block-height
    })

    (ok true)
  )
)

;; ============================================================
;; UPDATE FUNCTIONS
;; ============================================================

;; Update IPFS hash (e.g. add updated lab report) - producer only, before verification
(define-public (update-batch-ipfs (batch-id uint) (new-ipfs-hash (string-ascii 64)))
  (let ((batch (unwrap! (map-get? batches batch-id) ERR-BATCH-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get producer batch)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status batch) STATUS-PENDING) ERR-BATCH-ALREADY-VERIFIED)
    (asserts! (> (len new-ipfs-hash) u0) ERR-INVALID-PARAMS)
    (map-set batches batch-id (merge batch { ipfs-hash: new-ipfs-hash }))
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Get full batch details
(define-read-only (get-batch (batch-id uint))
  (map-get? batches batch-id)
)

;; Get verification details for a batch
(define-read-only (get-batch-verification (batch-id uint))
  (map-get? batch-verifications batch-id)
)

;; Get producer info
(define-read-only (get-producer (addr principal))
  (map-get? producers addr)
)

;; Get verifier info
(define-read-only (get-verifier (addr principal))
  (map-get? verifiers addr)
)

;; Check whether a batch is authentic (exists + verified + not revoked)
(define-read-only (is-authentic (batch-id uint))
  (match (map-get? batches batch-id)
    batch (is-eq (get status batch) STATUS-VERIFIED)
    false
  )
)

;; Get batch status as a human-readable label
(define-read-only (get-batch-status-label (batch-id uint))
  (match (map-get? batches batch-id)
    batch
      (let ((s (get status batch)))
        (if (is-eq s STATUS-PENDING)
          (ok "pending")
          (if (is-eq s STATUS-VERIFIED)
            (ok "verified")
            (ok "revoked")
          )
        )
      )
    ERR-BATCH-NOT-FOUND
  )
)

;; Count how many times a batch has been transferred
(define-read-only (get-transfer-count (batch-id uint))
  (default-to u0 (map-get? batch-transfer-count batch-id))
)

;; Get the batch ID at a particular index in an owner's portfolio
(define-read-only (get-owner-batch-at (owner principal) (index uint))
  (map-get? owner-batch-index { owner: owner, index: index })
)

;; Get number of batches held by an owner
(define-read-only (get-owner-batch-count (owner principal))
  (default-to u0 (map-get? owner-batch-count owner))
)

;; Get protocol-level statistics
(define-read-only (get-protocol-stats)
  {
    total-batches: (var-get total-batches),
    total-verified: (var-get total-verified),
    total-revoked: (var-get total-revoked),
    next-batch-id: (var-get next-batch-id),
    protocol-fee: (var-get protocol-fee),
    fee-recipient: (var-get fee-recipient)
  }
)

;; Verify a lot-code on a specific batch (supply-chain lookup helper)
(define-read-only (verify-lot-code (batch-id uint) (lot-code (string-ascii 32)))
  (match (map-get? batches batch-id)
    batch
      (ok {
        match: (is-eq (get lot-code batch) lot-code),
        authentic: (is-eq (get status batch) STATUS-VERIFIED),
        producer: (get producer batch),
        spice-type: (get spice-type batch),
        origin-country: (get origin-country batch)
      })
    ERR-BATCH-NOT-FOUND
  )
)

;; Get full provenance summary for a batch
(define-read-only (get-provenance (batch-id uint))
  (match (map-get? batches batch-id)
    batch
      (ok {
        batch-id: batch-id,
        producer: (get producer batch),
        spice-type: (get spice-type batch),
        variety: (get variety batch),
        harvest-year: (get harvest-year batch),
        harvest-season: (get harvest-season batch),
        origin-country: (get origin-country batch),
        origin-region: (get origin-region batch),
        weight-grams: (get weight-grams batch),
        lot-code: (get lot-code batch),
        ipfs-hash: (get ipfs-hash batch),
        status: (get status batch),
        minted-block: (get minted-block batch),
        current-owner: (get owner batch),
        transfer-count: (default-to u0 (map-get? batch-transfer-count batch-id)),
        verification: (map-get? batch-verifications batch-id)
      })
    ERR-BATCH-NOT-FOUND
  )
)

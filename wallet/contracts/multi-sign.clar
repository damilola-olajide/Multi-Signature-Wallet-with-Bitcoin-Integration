;; Multi-Signature Wallet with Bitcoin Integration
;; A robust wallet requiring multiple signatures for transaction execution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-signer (err u101))
(define-constant err-invalid-threshold (err u102))
(define-constant err-tx-not-found (err u103))
(define-constant err-already-signed (err u104))
(define-constant err-already-executed (err u105))
(define-constant err-insufficient-signatures (err u106))
(define-constant err-invalid-amount (err u107))
(define-constant err-transfer-failed (err u108))
(define-constant err-signer-exists (err u109))
(define-constant err-cannot-remove-self (err u110))
(define-constant err-min-signers (err u111))
(define-constant err-expired (err u112))
(define-constant err-invalid-principal (err u113))
(define-constant err-invalid-expiry (err u114))

;; Data Variables
(define-data-var signature-threshold uint u2)
(define-data-var transaction-nonce uint u0)
(define-data-var wallet-active bool true)
(define-data-var max-expiry-blocks uint u52560)

;; Data Maps
(define-map signers principal bool)

(define-map transactions
  uint
  {
    recipient: principal,
    amount: uint,
    btc-amount: (optional uint),
    btc-recipient: (optional (buff 40)),
    executed: bool,
    signatures: uint,
    created-at: uint,
    expiry: uint,
    memo: (string-ascii 256)
  }
)

(define-map transaction-signatures
  { tx-id: uint, signer: principal }
  bool
)

(define-map btc-transactions
  uint
  {
    btc-tx-hash: (buff 32),
    amount: uint,
    confirmed: bool,
    block-height: uint
  }
)

;; Private Functions
(define-private (is-signer (address principal))
  (default-to false (map-get? signers address))
)

(define-private (has-signed (tx-id uint) (signer principal))
  (default-to false (map-get? transaction-signatures { tx-id: tx-id, signer: signer }))
)

(define-private (is-transaction-expired (tx-id uint))
  (match (map-get? transactions tx-id)
    tx-data (> block-height (get expiry tx-data))
    true
  )
)

;; Read-Only Functions
(define-read-only (get-signature-threshold)
  (var-get signature-threshold)
)

(define-read-only (get-transaction (tx-id uint))
  (map-get? transactions tx-id)
)

(define-read-only (is-wallet-active)
  (var-get wallet-active)
)

(define-read-only (check-signer (address principal))
  (is-signer address)
)

(define-read-only (get-transaction-signatures (tx-id uint))
  (match (map-get? transactions tx-id)
    tx-data (ok (get signatures tx-data))
    err-tx-not-found
  )
)

(define-read-only (has-signer-signed (tx-id uint) (signer principal))
  (ok (has-signed tx-id signer))
)

(define-read-only (get-btc-transaction (tx-id uint))
  (map-get? btc-transactions tx-id)
)

(define-read-only (get-current-nonce)
  (var-get transaction-nonce)
)

(define-read-only (get-balance)
  (ok (stx-get-balance (as-contract tx-sender)))
)

;; Public Functions - Signer Management
(define-public (add-signer (new-signer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-eq new-signer contract-owner)) err-invalid-principal)
    (asserts! (not (is-signer new-signer)) err-signer-exists)
    (map-set signers new-signer true)
    (ok true)
  )
)

(define-public (remove-signer (signer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-eq signer tx-sender)) err-cannot-remove-self)
    (asserts! (is-signer signer) err-not-signer)
    (map-delete signers signer)
    (ok true)
  )
)

(define-public (update-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-threshold u0) err-invalid-threshold)
    (asserts! (<= new-threshold u10) err-invalid-threshold)
    (var-set signature-threshold new-threshold)
    (ok true)
  )
)

(define-public (toggle-wallet-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set wallet-active (not (var-get wallet-active)))
    (ok (var-get wallet-active))
  )
)

(define-public (update-max-expiry (new-max uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-max u0) err-invalid-expiry)
    (var-set max-expiry-blocks new-max)
    (ok true)
  )
)

;; Transaction Creation
(define-public (propose-transaction 
    (recipient principal) 
    (amount uint) 
    (expiry-blocks uint)
    (memo (string-ascii 256))
  )
  (let
    (
      (tx-id (var-get transaction-nonce))
      (validated-expiry (if (<= expiry-blocks (var-get max-expiry-blocks)) 
                           expiry-blocks 
                           (var-get max-expiry-blocks)))
      (expiry-height (+ block-height validated-expiry))
      (validated-recipient recipient)
      (validated-memo memo)
    )
    (asserts! (var-get wallet-active) err-owner-only)
    (asserts! (is-signer tx-sender) err-not-signer)
    (asserts! (not (is-eq validated-recipient (as-contract tx-sender))) err-invalid-principal)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> expiry-blocks u0) err-invalid-expiry)
    (map-set transactions tx-id {
      recipient: validated-recipient,
      amount: amount,
      btc-amount: none,
      btc-recipient: none,
      executed: false,
      signatures: u0,
      created-at: block-height,
      expiry: expiry-height,
      memo: validated-memo
    })
    (var-set transaction-nonce (+ tx-id u1))
    (ok tx-id)
  )
)

(define-public (propose-btc-transaction
    (recipient principal)
    (stx-amount uint)
    (btc-amount uint)
    (btc-recipient (buff 40))
    (expiry-blocks uint)
    (memo (string-ascii 256))
  )
  (let
    (
      (tx-id (var-get transaction-nonce))
      (validated-expiry (if (<= expiry-blocks (var-get max-expiry-blocks)) 
                           expiry-blocks 
                           (var-get max-expiry-blocks)))
      (expiry-height (+ block-height validated-expiry))
    )
    (asserts! (var-get wallet-active) err-owner-only)
    (asserts! (is-signer tx-sender) err-not-signer)
    (asserts! (> stx-amount u0) err-invalid-amount)
    (asserts! (> btc-amount u0) err-invalid-amount)
    (asserts! (> expiry-blocks u0) err-invalid-expiry)
    (asserts! (> (len btc-recipient) u0) err-invalid-principal)
    (map-set transactions tx-id {
      recipient: recipient,
      amount: stx-amount,
      btc-amount: (some btc-amount),
      btc-recipient: (some btc-recipient),
      executed: false,
      signatures: u0,
      created-at: block-height,
      expiry: expiry-height,
      memo: memo
    })
    (var-set transaction-nonce (+ tx-id u1))
    (ok tx-id)
  )
)

;; Transaction Signing and Execution
(define-public (sign-transaction (tx-id uint))
  (let
    (
      (tx (unwrap! (map-get? transactions tx-id) err-tx-not-found))
    )
    (asserts! (var-get wallet-active) err-owner-only)
    (asserts! (is-signer tx-sender) err-not-signer)
    (asserts! (< tx-id (var-get transaction-nonce)) err-tx-not-found)
    (asserts! (not (get executed tx)) err-already-executed)
    (asserts! (not (has-signed tx-id tx-sender)) err-already-signed)
    (asserts! (not (is-transaction-expired tx-id)) err-expired)
    (map-set transaction-signatures 
      { tx-id: tx-id, signer: tx-sender } 
      true
    )
    (map-set transactions tx-id 
      (merge tx { signatures: (+ (get signatures tx) u1) })
    )
    (ok true)
  )
)

(define-public (execute-transaction (tx-id uint))
  (let
    (
      (tx (unwrap! (map-get? transactions tx-id) err-tx-not-found))
      (recipient (get recipient tx))
      (amount (get amount tx))
    )
    (asserts! (var-get wallet-active) err-owner-only)
    (asserts! (is-signer tx-sender) err-not-signer)
    (asserts! (< tx-id (var-get transaction-nonce)) err-tx-not-found)
    (asserts! (not (get executed tx)) err-already-executed)
    (asserts! (not (is-transaction-expired tx-id)) err-expired)
    (asserts! (>= (get signatures tx) (var-get signature-threshold)) err-insufficient-signatures)
    (unwrap! (as-contract (stx-transfer? amount tx-sender recipient)) err-transfer-failed)
    (map-set transactions tx-id (merge tx { executed: true }))
    (ok true)
  )
)

;; Bitcoin Integration
(define-public (record-btc-transaction
    (tx-id uint)
    (btc-tx-hash (buff 32))
    (btc-amount uint)
    (block-height-recorded uint)
  )
  (begin
    (asserts! (is-signer tx-sender) err-not-signer)
    (asserts! (< tx-id (var-get transaction-nonce)) err-tx-not-found)
    (asserts! (> btc-amount u0) err-invalid-amount)
    (asserts! (> (len btc-tx-hash) u0) err-invalid-principal)
    (asserts! (>= block-height-recorded block-height) err-invalid-expiry)
    (asserts! (is-none (map-get? btc-transactions tx-id)) err-already-executed)
    (map-set btc-transactions tx-id {
      btc-tx-hash: btc-tx-hash,
      amount: btc-amount,
      confirmed: false,
      block-height: block-height-recorded
    })
    (ok true)
  )
)

(define-public (confirm-btc-transaction (tx-id uint))
  (let
    (
      (btc-tx (unwrap! (map-get? btc-transactions tx-id) err-tx-not-found))
    )
    (asserts! (is-signer tx-sender) err-not-signer)
    (asserts! (< tx-id (var-get transaction-nonce)) err-tx-not-found)
    (asserts! (not (get confirmed btc-tx)) err-already-executed)
    (map-set btc-transactions tx-id 
      (merge btc-tx { confirmed: true })
    )
    (ok true)
  )
)

;; Emergency Functions
(define-public (revoke-signature (tx-id uint))
  (let
    (
      (tx (unwrap! (map-get? transactions tx-id) err-tx-not-found))
    )
    (asserts! (is-signer tx-sender) err-not-signer)
    (asserts! (< tx-id (var-get transaction-nonce)) err-tx-not-found)
    (asserts! (has-signed tx-id tx-sender) err-not-signer)
    (asserts! (not (get executed tx)) err-already-executed)
    (map-delete transaction-signatures { tx-id: tx-id, signer: tx-sender })
    (map-set transactions tx-id 
      (merge tx { signatures: (- (get signatures tx) u1) })
    )
    (ok true)
  )
)

;; Initialize signers
(define-public (initialize-signers (signer-list (list 10 principal)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map add-signer-init signer-list))
  )
)

(define-private (add-signer-init (signer principal))
  (begin
    (map-set signers signer true)
    true
  )
)

;; Deposit STX to contract
(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (stx-transfer? amount tx-sender (as-contract tx-sender))
  )
)
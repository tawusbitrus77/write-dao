;; WriteDAO - Blockchain Writer DAO IP Registry
;; A decentralized system for tokenizing intellectual property ownership

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-not-member (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-proposal-not-found (err u106))
(define-constant err-already-voted (err u107))
(define-constant err-proposal-expired (err u108))
(define-constant err-proposal-not-passed (err u109))
(define-constant err-invalid-recipient (err u110))
(define-constant err-unauthorized (err u111))
(define-constant err-work-not-found (err u112))
(define-constant err-invalid-shares (err u113))

;; Data Variables
(define-data-var work-id-nonce uint u0)
(define-data-var proposal-id-nonce uint u0)
(define-data-var total-members uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var minimum-quorum uint u50) ;; 50% quorum requirement

;; Data Maps

;; Member management
(define-map members
  principal
  {
    joined-at: uint,
    voting-power: uint,
    total-works: uint,
    is-active: bool
  }
)

;; Intellectual property works registry
(define-map works
  uint
  {
    title: (string-ascii 100),
    creator: principal,
    content-hash: (string-ascii 64),
    description: (string-utf8 500),
    created-at: uint,
    total-supply: uint,
    is-active: bool
  }
)

;; Token balances for ownership shares
(define-map token-balances
  { work-id: uint, owner: principal }
  uint
)

;; Governance proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    amount: uint,
    recipient: principal,
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    expires-at: uint,
    executed: bool,
    proposal-type: (string-ascii 20)
  }
)

;; Vote tracking
(define-map votes
  { proposal-id: uint, voter: principal }
  bool
)

;; Royalty tracking per member
(define-map royalty-balances
  principal
  uint
)

;; Work royalty allocations
(define-map work-royalties
  uint
  uint
)

;; Treasury contributions
(define-map member-contributions
  principal
  uint
)

;; Private Functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-member (account principal))
  (match (map-get? members account)
    member (get is-active member)
    false
  )
)

(define-private (get-member-voting-power (account principal))
  (match (map-get? members account)
    member (get voting-power member)
    u0
  )
)

(define-private (calculate-quorum (total-votes uint))
  (let
    (
      (required-votes (/ (* (var-get total-members) (var-get minimum-quorum)) u100))
    )
    (>= total-votes required-votes)
  )
)

(define-private (has-proposal-passed (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (let
        (
          (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
          (quorum-met (calculate-quorum total-votes))
          (majority (> (get votes-for proposal) (get votes-against proposal)))
        )
        (and quorum-met majority)
      )
    false
  )
)

(define-private (is-proposal-active (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (and
        (not (get executed proposal))
        (< stacks-block-height (get expires-at proposal))
      )
    false
  )
)

;; Read-only Functions

(define-read-only (get-work (work-id uint))
  (map-get? works work-id)
)

(define-read-only (get-member-info (account principal))
  (map-get? members account)
)

(define-read-only (get-token-balance (work-id uint) (owner principal))
  (default-to u0 (map-get? token-balances { work-id: work-id, owner: owner }))
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (has-voted (proposal-id uint) (voter principal))
  (default-to false (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (get-royalty-balance (account principal))
  (default-to u0 (map-get? royalty-balances account))
)

(define-read-only (get-work-royalties (work-id uint))
  (default-to u0 (map-get? work-royalties work-id))
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-total-members)
  (var-get total-members)
)

(define-read-only (get-member-contribution (account principal))
  (default-to u0 (map-get? member-contributions account))
)

(define-read-only (get-next-work-id)
  (var-get work-id-nonce)
)

(define-read-only (get-next-proposal-id)
  (var-get proposal-id-nonce)
)

;; Public Functions

;; Member Management

(define-public (join-dao)
  (let
    (
      (caller tx-sender)
    )
    (asserts! (not (is-member caller)) err-already-exists)
    (map-set members caller
      {
        joined-at: stacks-block-height,
        voting-power: u1,
        total-works: u0,
        is-active: true
      }
    )
    (var-set total-members (+ (var-get total-members) u1))
    (ok true)
  )
)

(define-public (update-voting-power (member principal) (new-power uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-member member) err-not-member)
    (match (map-get? members member)
      current-member
        (begin
          (map-set members member
            (merge current-member { voting-power: new-power })
          )
          (ok true)
        )
      err-not-found
    )
  )
)

;; IP Registration and Management

(define-public (register-work
  (title (string-ascii 100))
  (content-hash (string-ascii 64))
  (description (string-utf8 500))
  (initial-supply uint)
)
  (let
    (
      (work-id (var-get work-id-nonce))
      (caller tx-sender)
    )
    (asserts! (is-member caller) err-not-member)
    (asserts! (> initial-supply u0) err-invalid-amount)
    (map-set works work-id
      {
        title: title,
        creator: caller,
        content-hash: content-hash,
        description: description,
        created-at: stacks-block-height,
        total-supply: initial-supply,
        is-active: true
      }
    )
    (map-set token-balances { work-id: work-id, owner: caller } initial-supply)
    (match (map-get? members caller)
      member
        (map-set members caller
          (merge member { total-works: (+ (get total-works member) u1) })
        )
      false
    )
    (var-set work-id-nonce (+ work-id u1))
    (ok work-id)
  )
)

(define-public (update-work-status (work-id uint) (active bool))
  (let
    (
      (caller tx-sender)
    )
    (match (map-get? works work-id)
      work
        (begin
          (asserts! (is-eq caller (get creator work)) err-unauthorized)
          (map-set works work-id
            (merge work { is-active: active })
          )
          (ok true)
        )
      err-work-not-found
    )
  )
)

;; Token Operations

(define-public (transfer-tokens
  (work-id uint)
  (amount uint)
  (recipient principal)
)
  (let
    (
      (caller tx-sender)
      (sender-balance (get-token-balance work-id caller))
      (recipient-balance (get-token-balance work-id recipient))
    )
    (asserts! (is-some (map-get? works work-id)) err-work-not-found)
    (asserts! (>= sender-balance amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (is-eq caller recipient)) err-invalid-recipient)
    (map-set token-balances
      { work-id: work-id, owner: caller }
      (- sender-balance amount)
    )
    (map-set token-balances
      { work-id: work-id, owner: recipient }
      (+ recipient-balance amount)
    )
    (ok true)
  )
)

(define-public (mint-additional-tokens (work-id uint) (amount uint))
  (let
    (
      (caller tx-sender)
    )
    (match (map-get? works work-id)
      work
        (begin
          (asserts! (is-eq caller (get creator work)) err-unauthorized)
          (asserts! (> amount u0) err-invalid-amount)
          (let
            (
              (current-balance (get-token-balance work-id caller))
              (new-supply (+ (get total-supply work) amount))
            )
            (map-set works work-id
              (merge work { total-supply: new-supply })
            )
            (map-set token-balances
              { work-id: work-id, owner: caller }
              (+ current-balance amount)
            )
            (ok true)
          )
        )
      err-work-not-found
    )
  )
)

;; Governance

(define-public (create-proposal
  (title (string-ascii 100))
  (description (string-utf8 500))
  (amount uint)
  (recipient principal)
  (proposal-type (string-ascii 20))
  (duration uint)
)
  (let
    (
      (proposal-id (var-get proposal-id-nonce))
      (caller tx-sender)
    )
    (asserts! (is-member caller) err-not-member)
    (map-set proposals proposal-id
      {
        proposer: caller,
        title: title,
        description: description,
        amount: amount,
        recipient: recipient,
        votes-for: u0,
        votes-against: u0,
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height duration),
        executed: false,
        proposal-type: proposal-type
      }
    )
    (var-set proposal-id-nonce (+ proposal-id u1))
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (caller tx-sender)
      (voting-power (get-member-voting-power caller))
    )
    (asserts! (is-member caller) err-not-member)
    (asserts! (is-proposal-active proposal-id) err-proposal-expired)
    (asserts! (not (has-voted proposal-id caller)) err-already-voted)
    (match (map-get? proposals proposal-id)
      proposal
        (begin
          (if vote-for
            (map-set proposals proposal-id
              (merge proposal { votes-for: (+ (get votes-for proposal) voting-power) })
            )
            (map-set proposals proposal-id
              (merge proposal { votes-against: (+ (get votes-against proposal) voting-power) })
            )
          )
          (map-set votes { proposal-id: proposal-id, voter: caller } true)
          (ok true)
        )
      err-proposal-not-found
    )
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-member caller) err-not-member)
    (asserts! (has-proposal-passed proposal-id) err-proposal-not-passed)
    (match (map-get? proposals proposal-id)
      proposal
        (begin
          (asserts! (not (get executed proposal)) err-already-exists)
          (asserts! (< stacks-block-height (get expires-at proposal)) err-proposal-expired)
          (map-set proposals proposal-id
            (merge proposal { executed: true })
          )
          (ok true)
        )
      err-proposal-not-found
    )
  )
)

;; Royalty Management

(define-public (deposit-royalties (work-id uint) (amount uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-some (map-get? works work-id)) err-work-not-found)
    (asserts! (> amount u0) err-invalid-amount)
    (let
      (
        (current-royalties (get-work-royalties work-id))
      )
      (map-set work-royalties work-id (+ current-royalties amount))
      (ok true)
    )
  )
)

(define-public (claim-royalties (work-id uint))
  (let
    (
      (caller tx-sender)
      (token-balance (get-token-balance work-id caller))
    )
    (asserts! (is-some (map-get? works work-id)) err-work-not-found)
    (asserts! (> token-balance u0) err-insufficient-balance)
    (match (map-get? works work-id)
      work
        (let
          (
            (total-royalties (get-work-royalties work-id))
            (total-supply (get total-supply work))
            (share (/ (* total-royalties token-balance) total-supply))
            (current-balance (get-royalty-balance caller))
          )
          (asserts! (> share u0) err-invalid-amount)
          (map-set royalty-balances caller (+ current-balance share))
          (map-set work-royalties work-id (- total-royalties share))
          (ok share)
        )
      err-work-not-found
    )
  )
)

(define-public (withdraw-royalties (amount uint))
  (let
    (
      (caller tx-sender)
      (balance (get-royalty-balance caller))
    )
    (asserts! (>= balance amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)
    (map-set royalty-balances caller (- balance amount))
    (ok true)
  )
)

;; Treasury Management

(define-public (contribute-to-treasury (amount uint))
  (let
    (
      (caller tx-sender)
      (current-contribution (get-member-contribution caller))
    )
    (asserts! (is-member caller) err-not-member)
    (asserts! (> amount u0) err-invalid-amount)
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (map-set member-contributions caller (+ current-contribution amount))
    (ok true)
  )
)

(define-public (withdraw-from-treasury (amount uint) (recipient principal))
  (let
    (
      (caller tx-sender)
      (current-balance (var-get treasury-balance))
    )
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (>= current-balance amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)
    (var-set treasury-balance (- current-balance amount))
    (ok true)
  )
)

(define-public (set-minimum-quorum (new-quorum uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (<= new-quorum u100) err-invalid-amount)
    (var-set minimum-quorum new-quorum)
    (ok true)
  )
)

;; Administrative Functions

(define-public (deactivate-member (member principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-member member) err-not-member)
    (match (map-get? members member)
      current-member
        (begin
          (map-set members member
            (merge current-member { is-active: false })
          )
          (ok true)
        )
      err-not-found
    )
  )
)

(define-public (reactivate-member (member principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (match (map-get? members member)
      current-member
        (begin
          (map-set members member
            (merge current-member { is-active: true })
          )
          (ok true)
        )
      err-not-found
    )
  )
)

;; title: ip-registry
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;


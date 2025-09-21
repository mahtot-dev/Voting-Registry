;; Token-Curated Registry (TCR) Smart Contract
;; A comprehensive implementation with all TCR features

;; ===== CONSTANTS =====
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ALREADY_EXISTS (err u101))
(define-constant ERR_NOT_FOUND (err u102))
(define-constant ERR_INSUFFICIENT_BALANCE (err u103))
(define-constant ERR_INVALID_AMOUNT (err u104))
(define-constant ERR_CHALLENGE_EXPIRED (err u105))
(define-constant ERR_CHALLENGE_NOT_EXPIRED (err u106))
(define-constant ERR_ALREADY_VOTED (err u107))
(define-constant ERR_INVALID_VOTE (err u108))
(define-constant ERR_REVEAL_PERIOD_ACTIVE (err u109))
(define-constant ERR_COMMIT_PERIOD_EXPIRED (err u110))
(define-constant ERR_INVALID_REVEAL (err u111))
(define-constant ERR_ALREADY_REVEALED (err u112))
(define-constant ERR_NOT_CHALLENGED (err u113))
(define-constant ERR_INVALID_STATUS (err u114))
(define-constant ERR_INVALID_INPUT (err u115))

;; Registry parameters
(define-constant MIN_DEPOSIT u1000000) ;; 1 STX minimum deposit
(define-constant CHALLENGE_PERIOD u144) ;; ~24 hours in blocks
(define-constant COMMIT_PERIOD u72) ;; ~12 hours for commit phase
(define-constant REVEAL_PERIOD u72) ;; ~12 hours for reveal phase
(define-constant MAX_UINT u340282366920938463463374607431768211455) ;; Max uint value

;; ===== DATA STRUCTURES =====

;; Listing status enum
(define-constant STATUS_APPLIED u0)
(define-constant STATUS_LISTED u1)
(define-constant STATUS_CHALLENGED u2)
(define-constant STATUS_REJECTED u3)

;; Vote choices
(define-constant VOTE_SUPPORT u1)
(define-constant VOTE_REJECT u2)

;; Data maps
(define-map listings
  { listing-id: uint }
  {
    applicant: principal,
    data-hash: (buff 32),
    deposit: uint,
    application-block: uint,
    status: uint,
    whitelisted: bool
  }
)

(define-map challenges
  { challenge-id: uint }
  {
    listing-id: uint,
    challenger: principal,
    reward-pool: uint,
    commit-end-block: uint,
    reveal-end-block: uint,
    votes-for: uint,
    votes-against: uint,
    resolved: bool
  }
)

(define-map commits
  { challenge-id: uint, voter: principal }
  {
    commit-hash: (buff 32),
    num-tokens: uint,
    revealed: bool
  }
)

(define-map reveals
  { challenge-id: uint, voter: principal }
  {
    choice: uint,
    salt: uint,
    num-tokens: uint
  }
)

(define-map user-balances
  { user: principal }
  { balance: uint }
)

;; Data variables
(define-data-var listing-nonce uint u0)
(define-data-var challenge-nonce uint u0)
(define-data-var total-supply uint u1000000000000) ;; 1M tokens with 6 decimals

;; ===== PRIVATE FUNCTIONS =====

;; Input validation functions
(define-private (is-valid-listing-id (listing-id uint))
  (and (> listing-id u0) (<= listing-id (var-get listing-nonce)))
)

(define-private (is-valid-challenge-id (challenge-id uint))
  (and (> challenge-id u0) (<= challenge-id (var-get challenge-nonce)))
)

(define-private (is-valid-amount (amount uint))
  (and (> amount u0) (< amount MAX_UINT))
)

(define-private (is-valid-data-hash (data-hash (buff 32)))
  (> (len data-hash) u0)
)

(define-private (is-valid-commit-hash (commit-hash (buff 32)))
  (> (len commit-hash) u0)
)

;; Generate next listing ID
(define-private (get-next-listing-id)
  (begin
    (var-set listing-nonce (+ (var-get listing-nonce) u1))
    (var-get listing-nonce)
  )
)

;; Generate next challenge ID
(define-private (get-next-challenge-id)
  (begin
    (var-set challenge-nonce (+ (var-get challenge-nonce) u1))
    (var-get challenge-nonce)
  )
)

;; Check if user has sufficient balance
(define-private (has-sufficient-balance (user principal) (amount uint))
  (let ((balance (default-to u0 (get balance (map-get? user-balances { user: user })))))
    (>= balance amount)
  )
)

;; Transfer tokens between users
(define-private (transfer-tokens (from principal) (to principal) (amount uint))
  (let (
    (from-balance (default-to u0 (get balance (map-get? user-balances { user: from }))))
    (to-balance (default-to u0 (get balance (map-get? user-balances { user: to }))))
  )
    (if (>= from-balance amount)
      (begin
        (map-set user-balances { user: from } { balance: (- from-balance amount) })
        (map-set user-balances { user: to } { balance: (+ to-balance amount) })
        (ok true)
      )
      ERR_INSUFFICIENT_BALANCE
    )
  )
)

;; Calculate vote reward
(define-private (calculate-reward (total-winning-tokens uint) (user-tokens uint) (reward-pool uint))
  (if (> total-winning-tokens u0)
    (/ (* user-tokens reward-pool) total-winning-tokens)
    u0
  )
)

;; Hash commit for vote
(define-private (hash-commit (choice uint) (salt uint) (voter principal))
  (keccak256 (concat (concat (unwrap-panic (to-consensus-buff? choice)) 
                            (unwrap-panic (to-consensus-buff? salt)))
                    (unwrap-panic (to-consensus-buff? voter))))
)

;; ===== PUBLIC FUNCTIONS =====

;; Initialize token balance for users (for testing purposes)
(define-public (initialize-balance (amount uint))
  (begin
    (asserts! (is-valid-amount amount) ERR_INVALID_INPUT)
    (asserts! (<= amount u10000000000) ERR_INVALID_AMOUNT) ;; Max 10K tokens
    (map-set user-balances { user: tx-sender } { balance: amount })
    (ok true)
  )
)

;; Get user balance
(define-read-only (get-balance (user principal))
  (default-to u0 (get balance (map-get? user-balances { user: user })))
)

;; Apply for listing
(define-public (apply (data-hash (buff 32)) (deposit uint))
  (let ((listing-id (get-next-listing-id)))
    ;; Input validation
    (asserts! (is-valid-data-hash data-hash) ERR_INVALID_INPUT)
    (asserts! (is-valid-amount deposit) ERR_INVALID_INPUT)
    (asserts! (>= deposit MIN_DEPOSIT) ERR_INVALID_AMOUNT)
    (asserts! (has-sufficient-balance tx-sender deposit) ERR_INSUFFICIENT_BALANCE)
    
    (try! (transfer-tokens tx-sender (as-contract tx-sender) deposit))
    
    (map-set listings 
      { listing-id: listing-id }
      {
        applicant: tx-sender,
        data-hash: data-hash,
        deposit: deposit,
        application-block: stacks-block-height,
        status: STATUS_APPLIED,
        whitelisted: false
      }
    )
    (ok listing-id)
  )
)

;; Challenge a listing
(define-public (challenge (listing-id uint) (deposit uint))
  (let (
    (listing (unwrap! (map-get? listings { listing-id: listing-id }) ERR_NOT_FOUND))
    (challenge-id (get-next-challenge-id))
  )
    ;; Input validation
    (asserts! (is-valid-listing-id listing-id) ERR_INVALID_INPUT)
    (asserts! (is-valid-amount deposit) ERR_INVALID_INPUT)
    (asserts! (>= deposit MIN_DEPOSIT) ERR_INVALID_AMOUNT)
    (asserts! (has-sufficient-balance tx-sender deposit) ERR_INSUFFICIENT_BALANCE)
    (asserts! (or (is-eq (get status listing) STATUS_APPLIED)
                  (is-eq (get status listing) STATUS_LISTED)) ERR_INVALID_STATUS)
    
    (try! (transfer-tokens tx-sender (as-contract tx-sender) deposit))
    
    ;; Update listing status
    (map-set listings 
      { listing-id: listing-id }
      (merge listing { status: STATUS_CHALLENGED })
    )
    
    ;; Create challenge
    (map-set challenges
      { challenge-id: challenge-id }
      {
        listing-id: listing-id,
        challenger: tx-sender,
        reward-pool: (+ deposit (get deposit listing)),
        commit-end-block: (+ stacks-block-height COMMIT_PERIOD),
        reveal-end-block: (+ stacks-block-height COMMIT_PERIOD REVEAL_PERIOD),
        votes-for: u0,
        votes-against: u0,
        resolved: false
      }
    )
    (ok challenge-id)
  )
)

;; Commit vote (commit-reveal scheme)
(define-public (commit-vote (challenge-id uint) (commit-hash (buff 32)) (num-tokens uint))
  (let ((challenge-data (unwrap! (map-get? challenges { challenge-id: challenge-id }) ERR_NOT_FOUND)))
    ;; Input validation
    (asserts! (is-valid-challenge-id challenge-id) ERR_INVALID_INPUT)
    (asserts! (is-valid-commit-hash commit-hash) ERR_INVALID_INPUT)
    (asserts! (is-valid-amount num-tokens) ERR_INVALID_INPUT)
    (asserts! (< stacks-block-height (get commit-end-block challenge-data)) ERR_COMMIT_PERIOD_EXPIRED)
    (asserts! (has-sufficient-balance tx-sender num-tokens) ERR_INSUFFICIENT_BALANCE)
    (asserts! (is-none (map-get? commits { challenge-id: challenge-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    
    (try! (transfer-tokens tx-sender (as-contract tx-sender) num-tokens))
    
    (map-set commits
      { challenge-id: challenge-id, voter: tx-sender }
      {
        commit-hash: commit-hash,
        num-tokens: num-tokens,
        revealed: false
      }
    )
    (ok true)
  )
)

;; Reveal vote
(define-public (reveal-vote (challenge-id uint) (choice uint) (salt uint))
  (let (
    (challenge-data (unwrap! (map-get? challenges { challenge-id: challenge-id }) ERR_NOT_FOUND))
    (commit (unwrap! (map-get? commits { challenge-id: challenge-id, voter: tx-sender }) ERR_NOT_FOUND))
  )
    ;; Input validation (validate choice before using it)
    (asserts! (is-valid-challenge-id challenge-id) ERR_INVALID_INPUT)
    (asserts! (or (is-eq choice VOTE_SUPPORT) (is-eq choice VOTE_REJECT)) ERR_INVALID_VOTE)
    (asserts! (> salt u0) ERR_INVALID_INPUT)
    
    ;; Now create expected hash after validation
    (let ((expected-hash (hash-commit choice salt tx-sender)))
      (asserts! (>= stacks-block-height (get commit-end-block challenge-data)) ERR_REVEAL_PERIOD_ACTIVE)
      (asserts! (< stacks-block-height (get reveal-end-block challenge-data)) ERR_CHALLENGE_EXPIRED)
      (asserts! (not (get revealed commit)) ERR_ALREADY_REVEALED)
      (asserts! (is-eq expected-hash (get commit-hash commit)) ERR_INVALID_REVEAL)
      
      ;; Mark as revealed
      (map-set commits
        { challenge-id: challenge-id, voter: tx-sender }
        (merge commit { revealed: true })
      )
      
      ;; Record reveal
      (map-set reveals
        { challenge-id: challenge-id, voter: tx-sender }
        {
          choice: choice,
          salt: salt,
          num-tokens: (get num-tokens commit)
        }
      )
      
      ;; Update vote counts
      (if (is-eq choice VOTE_SUPPORT)
        (map-set challenges
          { challenge-id: challenge-id }
          (merge challenge-data { votes-for: (+ (get votes-for challenge-data) (get num-tokens commit)) })
        )
        (map-set challenges
          { challenge-id: challenge-id }
          (merge challenge-data { votes-against: (+ (get votes-against challenge-data) (get num-tokens commit)) })
        )
      )
      (ok true)
    )
  )
)

;; Resolve challenge
(define-public (resolve-challenge (challenge-id uint))
  (let (
    (challenge-data (unwrap! (map-get? challenges { challenge-id: challenge-id }) ERR_NOT_FOUND))
    (listing (unwrap! (map-get? listings { listing-id: (get listing-id challenge-data) }) ERR_NOT_FOUND))
    (challenge-succeeded (> (get votes-against challenge-data) (get votes-for challenge-data)))
  )
    ;; Input validation
    (asserts! (is-valid-challenge-id challenge-id) ERR_INVALID_INPUT)
    (asserts! (>= stacks-block-height (get reveal-end-block challenge-data)) ERR_CHALLENGE_NOT_EXPIRED)
    (asserts! (not (get resolved challenge-data)) ERR_ALREADY_EXISTS)
    
    ;; Mark challenge as resolved
    (map-set challenges
      { challenge-id: challenge-id }
      (merge challenge-data { resolved: true })
    )
    
    ;; Update listing based on challenge result
    (if challenge-succeeded
      ;; Challenge succeeded - reject listing
      (begin
        (map-set listings
          { listing-id: (get listing-id challenge-data) }
          (merge listing { status: STATUS_REJECTED, whitelisted: false })
        )
        ;; Challenger gets reward
        (try! (transfer-tokens (as-contract tx-sender) (get challenger challenge-data) (get reward-pool challenge-data)))
      )
      ;; Challenge failed - list item
      (begin
        (map-set listings
          { listing-id: (get listing-id challenge-data) }
          (merge listing { status: STATUS_LISTED, whitelisted: true })
        )
        ;; Applicant gets deposit back
        (try! (transfer-tokens (as-contract tx-sender) (get applicant listing) (get deposit listing)))
      )
    )
    (ok challenge-succeeded)
  )
)

;; Claim voting reward
(define-public (claim-reward (challenge-id uint))
  (let (
    (challenge-data (unwrap! (map-get? challenges { challenge-id: challenge-id }) ERR_NOT_FOUND))
    (reveal (unwrap! (map-get? reveals { challenge-id: challenge-id, voter: tx-sender }) ERR_NOT_FOUND))
    (challenge-succeeded (> (get votes-against challenge-data) (get votes-for challenge-data)))
    (user-won (if challenge-succeeded 
                 (is-eq (get choice reveal) VOTE_REJECT)
                 (is-eq (get choice reveal) VOTE_SUPPORT)))
    (winning-tokens (if challenge-succeeded (get votes-against challenge-data) (get votes-for challenge-data)))
    (reward (if user-won 
               (calculate-reward winning-tokens (get num-tokens reveal) (get reward-pool challenge-data))
               u0))
  )
    ;; Input validation
    (asserts! (is-valid-challenge-id challenge-id) ERR_INVALID_INPUT)
    (asserts! (get resolved challenge-data) ERR_NOT_FOUND)
    (asserts! user-won ERR_UNAUTHORIZED)
    (asserts! (> reward u0) ERR_INVALID_AMOUNT)
    
    ;; Return staked tokens plus reward
    (try! (transfer-tokens (as-contract tx-sender) tx-sender (+ (get num-tokens reveal) reward)))
    
    ;; Remove reveal record to prevent double claiming
    (map-delete reveals { challenge-id: challenge-id, voter: tx-sender })
    (ok reward)
  )
)

;; Withdraw tokens (for losing votes or unrevealed commits)
(define-public (withdraw (challenge-id uint))
  (let (
    (challenge-data (unwrap! (map-get? challenges { challenge-id: challenge-id }) ERR_NOT_FOUND))
    (commit (unwrap! (map-get? commits { challenge-id: challenge-id, voter: tx-sender }) ERR_NOT_FOUND))
  )
    ;; Input validation
    (asserts! (is-valid-challenge-id challenge-id) ERR_INVALID_INPUT)
    (asserts! (get resolved challenge-data) ERR_NOT_FOUND)
    (asserts! (not (get revealed commit)) ERR_ALREADY_REVEALED)
    
    ;; Return unrevealed tokens
    (try! (transfer-tokens (as-contract tx-sender) tx-sender (get num-tokens commit)))
    
    ;; Remove commit record
    (map-delete commits { challenge-id: challenge-id, voter: tx-sender })
    (ok (get num-tokens commit))
  )
)

;; ===== READ-ONLY FUNCTIONS =====

;; Get listing details
(define-read-only (get-listing (listing-id uint))
  (map-get? listings { listing-id: listing-id })
)

;; Get challenge details  
(define-read-only (get-challenge (challenge-id uint))
  (map-get? challenges { challenge-id: challenge-id })
)

;; Check if listing is whitelisted
(define-read-only (is-whitelisted (listing-id uint))
  (match (map-get? listings { listing-id: listing-id })
    listing (get whitelisted listing)
    false
  )
)

;; Get commit details
(define-read-only (get-commit (challenge-id uint) (voter principal))
  (map-get? commits { challenge-id: challenge-id, voter: voter })
)

;; Get reveal details
(define-read-only (get-reveal (challenge-id uint) (voter principal))
  (map-get? reveals { challenge-id: challenge-id, voter: voter })
)

;; Get current nonces
(define-read-only (get-listing-nonce)
  (var-get listing-nonce)
)

(define-read-only (get-challenge-nonce)
  (var-get challenge-nonce)
)

;; Contract info
(define-read-only (get-contract-info)
  {
    min-deposit: MIN_DEPOSIT,
    challenge-period: CHALLENGE_PERIOD,
    commit-period: COMMIT_PERIOD,
    reveal-period: REVEAL_PERIOD,
    total-listings: (var-get listing-nonce),
    total-challenges: (var-get challenge-nonce)
  }
)
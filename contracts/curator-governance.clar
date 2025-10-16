;; MuseDAO Curator Governance Contract
;; This contract manages DAO governance, curator registration, and voting mechanisms

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_CURATOR_NOT_FOUND (err u201))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u202))
(define-constant ERR_ALREADY_VOTED (err u203))
(define-constant ERR_VOTING_ENDED (err u204))
(define-constant ERR_PROPOSAL_NOT_PASSED (err u205))
(define-constant ERR_PROPOSAL_ALREADY_EXECUTED (err u206))
(define-constant ERR_INSUFFICIENT_TOKENS (err u207))
(define-constant ERR_INVALID_INPUT (err u208))
(define-constant ERR_CURATOR_ALREADY_EXISTS (err u209))
(define-constant ERR_VOTING_NOT_STARTED (err u210))

;; Registration and proposal fees
(define-constant CURATOR_REGISTRATION_FEE u1000000) ;; 1 STX
(define-constant PROPOSAL_CREATION_FEE u500000) ;; 0.5 STX
(define-constant VOTING_PERIOD_BLOCKS u1008) ;; ~1 week
(define-constant EXECUTION_DELAY_BLOCKS u144) ;; ~1 day

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var total-curators uint u0)
(define-data-var total-proposals uint u0)
(define-data-var governance-token-supply uint u0)
(define-data-var proposal-threshold uint u100) ;; Minimum tokens to create proposal
(define-data-var voting-quorum uint u1000) ;; Minimum votes for valid proposal

;; Curator levels and reputation
(define-map curator-levels uint (string-ascii 50))

;; Curator registry
(define-map curators
  principal
  {
    curator-id: uint,
    name: (string-ascii 100),
    bio: (string-ascii 300),
    specialization: (string-ascii 100),
    registration-date: uint,
    reputation-score: uint,
    governance-tokens: uint,
    proposals-created: uint,
    votes-cast: uint,
    successful-votes: uint,
    level: uint,
    active: bool
  }
)

;; Proposal structure
(define-map proposals
  uint
  {
    proposal-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposer: principal,
    proposal-type: uint,
    target-id: uint, ;; artifact-id, collection-id, etc.
    creation-date: uint,
    voting-start: uint,
    voting-end: uint,
    execution-date: uint,
    yes-votes: uint,
    no-votes: uint,
    total-votes: uint,
    executed: bool,
    passed: bool
  }
)

;; Voting records
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool, ;; true for yes, false for no
    voting-power: uint,
    vote-date: uint
  }
)

;; Token balances and staking
(define-map token-balances
  principal
  {
    available-tokens: uint,
    staked-tokens: uint,
    earned-tokens: uint,
    last-claim-date: uint
  }
)

;; Proposal types mapping
(define-map proposal-types uint (string-ascii 50))

;; Curator achievements and badges
(define-map curator-achievements
  { curator: principal, achievement-id: uint }
  {
    achievement-name: (string-ascii 100),
    description: (string-ascii 200),
    earned-date: uint,
    badge-level: uint
  }
)

;; Voting delegation system
(define-map delegations
  principal
  {
    delegate-to: (optional principal),
    delegated-tokens: uint,
    delegation-date: uint
  }
)

;; Initialize curator levels
(map-insert curator-levels u1 "Novice Curator")
(map-insert curator-levels u2 "Associate Curator")
(map-insert curator-levels u3 "Senior Curator")
(map-insert curator-levels u4 "Master Curator")
(map-insert curator-levels u5 "Honorary Curator")

;; Initialize proposal types
(map-insert proposal-types u1 "Artifact Approval")
(map-insert proposal-types u2 "Collection Creation")
(map-insert proposal-types u3 "Policy Change")
(map-insert proposal-types u4 "Budget Allocation")
(map-insert proposal-types u5 "Curator Promotion")
(map-insert proposal-types u6 "Exhibition Approval")

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-valid-proposal-type (proposal-type uint))
  (is-some (map-get? proposal-types proposal-type))
)

(define-private (increment-curator-count)
  (var-set total-curators (+ (var-get total-curators) u1))
)

(define-private (increment-proposal-count)
  (var-set total-proposals (+ (var-get total-proposals) u1))
)

(define-private (calculate-curator-level (reputation uint))
  (if (<= reputation u10) u1
    (if (<= reputation u50) u2
      (if (<= reputation u100) u3
        (if (<= reputation u200) u4 u5)
      )
    )
  )
)

(define-private (calculate-voting-power (curator-tokens uint) (reputation-score uint))
  (+ curator-tokens (/ reputation-score u10))
)

;; Public functions

;; Register as a curator
(define-public (register-curator
    (name (string-ascii 100))
    (bio (string-ascii 300))
    (specialization (string-ascii 100))
  )
  (let (
    (curator-id (+ (var-get total-curators) u1))
  )
    (asserts! (is-none (map-get? curators tx-sender)) ERR_CURATOR_ALREADY_EXISTS)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len bio) u0) ERR_INVALID_INPUT)
    (asserts! (> (len specialization) u0) ERR_INVALID_INPUT)
    (asserts! (>= (stx-get-balance tx-sender) CURATOR_REGISTRATION_FEE) ERR_INSUFFICIENT_TOKENS)
    
    ;; Transfer registration fee
    (try! (stx-transfer? CURATOR_REGISTRATION_FEE tx-sender (as-contract tx-sender)))
    
    ;; Register curator
    (map-set curators tx-sender {
      curator-id: curator-id,
      name: name,
      bio: bio,
      specialization: specialization,
      registration-date: stacks-block-height,
      reputation-score: u0,
      governance-tokens: u100, ;; Starting tokens
      proposals-created: u0,
      votes-cast: u0,
      successful-votes: u0,
      level: u1,
      active: true
    })
    
    ;; Initialize token balance
    (map-set token-balances tx-sender {
      available-tokens: u100,
      staked-tokens: u0,
      earned-tokens: u0,
      last-claim-date: stacks-block-height
    })
    
    ;; Update token supply
    (var-set governance-token-supply (+ (var-get governance-token-supply) u100))
    
    (increment-curator-count)
    (ok curator-id)
  )
)

;; Create a new proposal
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (proposal-type uint)
    (target-id uint)
  )
  (let (
    (proposal-id (+ (var-get total-proposals) u1))
    (curator (unwrap! (map-get? curators tx-sender) ERR_CURATOR_NOT_FOUND))
    (token-balance (unwrap! (map-get? token-balances tx-sender) ERR_CURATOR_NOT_FOUND))
    (voting-start (+ stacks-block-height EXECUTION_DELAY_BLOCKS))
    (voting-end (+ voting-start VOTING_PERIOD_BLOCKS))
  )
    (asserts! (get active curator) ERR_UNAUTHORIZED)
    (asserts! (is-valid-proposal-type proposal-type) ERR_INVALID_INPUT)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    (asserts! (>= (get available-tokens token-balance) (var-get proposal-threshold)) ERR_INSUFFICIENT_TOKENS)
    (asserts! (>= (stx-get-balance tx-sender) PROPOSAL_CREATION_FEE) ERR_INSUFFICIENT_TOKENS)
    
    ;; Transfer proposal fee
    (try! (stx-transfer? PROPOSAL_CREATION_FEE tx-sender (as-contract tx-sender)))
    
    ;; Create proposal
    (map-set proposals proposal-id {
      proposal-id: proposal-id,
      title: title,
      description: description,
      proposer: tx-sender,
      proposal-type: proposal-type,
      target-id: target-id,
      creation-date: stacks-block-height,
      voting-start: voting-start,
      voting-end: voting-end,
      execution-date: u0,
      yes-votes: u0,
      no-votes: u0,
      total-votes: u0,
      executed: false,
      passed: false
    })
    
    ;; Update curator stats
    (map-set curators tx-sender (merge curator {
      proposals-created: (+ (get proposals-created curator) u1)
    }))
    
    (increment-proposal-count)
    (ok proposal-id)
  )
)

;; Vote on a proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    (curator (unwrap! (map-get? curators tx-sender) ERR_CURATOR_NOT_FOUND))
    (token-balance (unwrap! (map-get? token-balances tx-sender) ERR_CURATOR_NOT_FOUND))
    (voting-power (calculate-voting-power (get available-tokens token-balance) (get reputation-score curator)))
  )
    (asserts! (get active curator) ERR_UNAUTHORIZED)
    (asserts! (>= stacks-block-height (get voting-start proposal)) ERR_VOTING_NOT_STARTED)
    (asserts! (< stacks-block-height (get voting-end proposal)) ERR_VOTING_ENDED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    (asserts! (> voting-power u0) ERR_INSUFFICIENT_TOKENS)
    
    ;; Record vote
    (map-set votes { proposal-id: proposal-id, voter: tx-sender } {
      vote: vote,
      voting-power: voting-power,
      vote-date: stacks-block-height
    })
    
    ;; Update proposal vote counts
    (if vote
      (map-set proposals proposal-id (merge proposal {
        yes-votes: (+ (get yes-votes proposal) voting-power),
        total-votes: (+ (get total-votes proposal) voting-power)
      }))
      (map-set proposals proposal-id (merge proposal {
        no-votes: (+ (get no-votes proposal) voting-power),
        total-votes: (+ (get total-votes proposal) voting-power)
      }))
    )
    
    ;; Update curator stats
    (map-set curators tx-sender (merge curator {
      votes-cast: (+ (get votes-cast curator) u1)
    }))
    
    (ok true)
  )
)

;; Execute a proposal
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    (total-votes (get total-votes proposal))
    (yes-votes (get yes-votes proposal))
  )
    (asserts! (>= stacks-block-height (get voting-end proposal)) ERR_VOTING_NOT_STARTED)
    (asserts! (not (get executed proposal)) ERR_PROPOSAL_ALREADY_EXECUTED)
    (asserts! (>= total-votes (var-get voting-quorum)) ERR_INSUFFICIENT_TOKENS)
    (asserts! (> yes-votes (get no-votes proposal)) ERR_PROPOSAL_NOT_PASSED)
    
    ;; Mark proposal as executed and passed
    (map-set proposals proposal-id (merge proposal {
      executed: true,
      passed: true,
      execution-date: stacks-block-height
    }))
    
    ;; Reward proposer with tokens
    (let (
      (proposer (get proposer proposal))
      (proposer-balance (unwrap! (map-get? token-balances proposer) ERR_CURATOR_NOT_FOUND))
      (reward-tokens u50)
    )
      (map-set token-balances proposer (merge proposer-balance {
        available-tokens: (+ (get available-tokens proposer-balance) reward-tokens),
        earned-tokens: (+ (get earned-tokens proposer-balance) reward-tokens)
      }))
      
      ;; Update governance token supply
      (var-set governance-token-supply (+ (var-get governance-token-supply) reward-tokens))
    )
    
    (ok true)
  )
)

;; Claim curator rewards
(define-public (claim-curator-rewards)
  (let (
    (curator (unwrap! (map-get? curators tx-sender) ERR_CURATOR_NOT_FOUND))
    (token-balance (unwrap! (map-get? token-balances tx-sender) ERR_CURATOR_NOT_FOUND))
    (votes-cast (get votes-cast curator))
    (successful-votes (get successful-votes curator))
    (reward-tokens (+ votes-cast (* successful-votes u2)))
  )
    (asserts! (get active curator) ERR_UNAUTHORIZED)
    (asserts! (> reward-tokens u0) ERR_INSUFFICIENT_TOKENS)
    
    ;; Award tokens
    (map-set token-balances tx-sender (merge token-balance {
      available-tokens: (+ (get available-tokens token-balance) reward-tokens),
      earned-tokens: (+ (get earned-tokens token-balance) reward-tokens),
      last-claim-date: stacks-block-height
    }))
    
    ;; Update reputation and level
    (let (
      (new-reputation (+ (get reputation-score curator) reward-tokens))
      (new-level (calculate-curator-level new-reputation))
    )
      (map-set curators tx-sender (merge curator {
        reputation-score: new-reputation,
        governance-tokens: (+ (get governance-tokens curator) reward-tokens),
        level: new-level
      }))
    )
    
    ;; Update governance token supply
    (var-set governance-token-supply (+ (var-get governance-token-supply) reward-tokens))
    
    (ok reward-tokens)
  )
)

;; Stake governance tokens
(define-public (stake-tokens (amount uint))
  (let (
    (curator (unwrap! (map-get? curators tx-sender) ERR_CURATOR_NOT_FOUND))
    (token-balance (unwrap! (map-get? token-balances tx-sender) ERR_CURATOR_NOT_FOUND))
  )
    (asserts! (get active curator) ERR_UNAUTHORIZED)
    (asserts! (>= (get available-tokens token-balance) amount) ERR_INSUFFICIENT_TOKENS)
    (asserts! (> amount u0) ERR_INVALID_INPUT)
    
    (map-set token-balances tx-sender (merge token-balance {
      available-tokens: (- (get available-tokens token-balance) amount),
      staked-tokens: (+ (get staked-tokens token-balance) amount)
    }))
    
    (ok true)
  )
)

;; Update curator profile
(define-public (update-curator-profile
    (name (string-ascii 100))
    (bio (string-ascii 300))
    (specialization (string-ascii 100))
  )
  (let (
    (curator (unwrap! (map-get? curators tx-sender) ERR_CURATOR_NOT_FOUND))
  )
    (asserts! (get active curator) ERR_UNAUTHORIZED)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len bio) u0) ERR_INVALID_INPUT)
    (asserts! (> (len specialization) u0) ERR_INVALID_INPUT)
    
    (map-set curators tx-sender (merge curator {
      name: name,
      bio: bio,
      specialization: specialization
    }))
    (ok true)
  )
)

;; Admin functions
(define-public (deactivate-curator (curator-principal principal))
  (let (
    (curator (unwrap! (map-get? curators curator-principal) ERR_CURATOR_NOT_FOUND))
  )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (map-set curators curator-principal (merge curator {
      active: false
    }))
    (ok true)
  )
)

(define-public (update-voting-parameters (new-threshold uint) (new-quorum uint))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set proposal-threshold new-threshold)
    (var-set voting-quorum new-quorum)
    (ok true)
  )
)

(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-curator-info (curator-principal principal))
  (map-get? curators curator-principal)
)

(define-read-only (get-proposal-info (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote-info (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-token-balance (curator-principal principal))
  (map-get? token-balances curator-principal)
)

(define-read-only (get-curator-level-name (level uint))
  (map-get? curator-levels level)
)

(define-read-only (get-proposal-type-name (proposal-type uint))
  (map-get? proposal-types proposal-type)
)

(define-read-only (get-delegation-info (curator-principal principal))
  (map-get? delegations curator-principal)
)

(define-read-only (get-contract-stats)
  {
    owner: (var-get contract-owner),
    total-curators: (var-get total-curators),
    total-proposals: (var-get total-proposals),
    token-supply: (var-get governance-token-supply),
    proposal-threshold: (var-get proposal-threshold),
    voting-quorum: (var-get voting-quorum),
    curator-fee: CURATOR_REGISTRATION_FEE,
    proposal-fee: PROPOSAL_CREATION_FEE
  }
)

;; title: curator-governance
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


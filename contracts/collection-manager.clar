;; MuseDAO Collection Manager Contract
;; This contract manages digital artifacts, collections, and exhibitions

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ARTIFACT_NOT_FOUND (err u101))
(define-constant ERR_COLLECTION_NOT_FOUND (err u102))
(define-constant ERR_EXHIBITION_NOT_FOUND (err u103))
(define-constant ERR_INVALID_INPUT (err u104))
(define-constant ERR_ARTIFACT_ALREADY_EXISTS (err u105))
(define-constant ERR_INSUFFICIENT_FUNDS (err u106))
(define-constant ERR_EXHIBITION_FULL (err u107))
(define-constant ERR_EXHIBITION_EXPIRED (err u108))

;; Registration fee for artifacts (in microSTX)
(define-constant ARTIFACT_REGISTRATION_FEE u500000) ;; 0.5 STX
(define-constant EXHIBITION_CREATION_FEE u2000000) ;; 2 STX

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var total-artifacts uint u0)
(define-data-var total-collections uint u0)
(define-data-var total-exhibitions uint u0)
(define-data-var registration-enabled bool true)

;; Collection categories mapping
(define-map collection-categories uint (string-ascii 50))

;; Artifact structure
(define-map artifacts
  uint
  {
    artifact-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    creator: (string-ascii 100),
    owner: principal,
    category: uint,
    creation-date: uint,
    registration-date: uint,
    ipfs-hash: (string-ascii 64),
    verified: bool,
    featured: bool
  }
)

;; Collection structure
(define-map collections
  uint
  {
    collection-id: uint,
    name: (string-ascii 100),
    description: (string-ascii 300),
    curator: principal,
    category: uint,
    creation-date: uint,
    artifact-count: uint,
    public: bool
  }
)

;; Exhibition structure
(define-map exhibitions
  uint
  {
    exhibition-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 300),
    curator: principal,
    start-date: uint,
    end-date: uint,
    creation-date: uint,
    artifact-count: uint,
    max-artifacts: uint,
    featured: bool
  }
)

;; Artifact-Collection relationships
(define-map artifact-collections
  { artifact-id: uint, collection-id: uint }
  {
    added-date: uint,
    added-by: principal
  }
)

;; Artifact-Exhibition relationships
(define-map artifact-exhibitions
  { artifact-id: uint, exhibition-id: uint }
  {
    added-date: uint,
    display-order: uint
  }
)

;; Artifact metadata and provenance
(define-map artifact-provenance
  uint
  {
    previous-owners: (list 10 principal),
    transfer-history: (list 10 uint),
    authenticity-verified: bool,
    expert-notes: (string-ascii 200)
  }
)

;; User artifact ownership tracking
(define-map user-artifacts
  principal
  {
    owned-count: uint,
    created-count: uint,
    last-activity: uint
  }
)

;; Initialize collection categories
(map-insert collection-categories u1 "Fine Arts")
(map-insert collection-categories u2 "Historical Artifacts")
(map-insert collection-categories u3 "Natural History")
(map-insert collection-categories u4 "Science & Technology")
(map-insert collection-categories u5 "Cultural Heritage")
(map-insert collection-categories u6 "Literature")
(map-insert collection-categories u7 "Photography")
(map-insert collection-categories u8 "Archaeology")

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-valid-category (category-id uint))
  (is-some (map-get? collection-categories category-id))
)

(define-private (increment-artifact-count)
  (var-set total-artifacts (+ (var-get total-artifacts) u1))
)

(define-private (increment-collection-count)
  (var-set total-collections (+ (var-get total-collections) u1))
)

(define-private (increment-exhibition-count)
  (var-set total-exhibitions (+ (var-get total-exhibitions) u1))
)

;; Public functions

;; Register a new digital artifact
(define-public (register-artifact
    (title (string-ascii 100))
    (description (string-ascii 500))
    (creator (string-ascii 100))
    (category uint)
    (ipfs-hash (string-ascii 64))
  )
  (let (
    (artifact-id (+ (var-get total-artifacts) u1))
  )
    (asserts! (var-get registration-enabled) ERR_UNAUTHORIZED)
    (asserts! (is-valid-category category) ERR_INVALID_INPUT)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    (asserts! (> (len creator) u0) ERR_INVALID_INPUT)
    (asserts! (> (len ipfs-hash) u0) ERR_INVALID_INPUT)
    (asserts! (>= (stx-get-balance tx-sender) ARTIFACT_REGISTRATION_FEE) ERR_INSUFFICIENT_FUNDS)
    
    ;; Transfer registration fee
    (try! (stx-transfer? ARTIFACT_REGISTRATION_FEE tx-sender (as-contract tx-sender)))
    
    ;; Create artifact record
    (map-set artifacts artifact-id {
      artifact-id: artifact-id,
      title: title,
      description: description,
      creator: creator,
      owner: tx-sender,
      category: category,
      creation-date: stacks-block-height,
      registration-date: stacks-block-height,
      ipfs-hash: ipfs-hash,
      verified: false,
      featured: false
    })
    
    ;; Initialize provenance record
    (map-set artifact-provenance artifact-id {
      previous-owners: (list tx-sender),
      transfer-history: (list stacks-block-height),
      authenticity-verified: false,
      expert-notes: ""
    })
    
    ;; Update user artifact count
    (match (map-get? user-artifacts tx-sender)
      existing-user
        (map-set user-artifacts tx-sender (merge existing-user {
          owned-count: (+ (get owned-count existing-user) u1),
          created-count: (+ (get created-count existing-user) u1),
          last-activity: stacks-block-height
        }))
      (map-set user-artifacts tx-sender {
        owned-count: u1,
        created-count: u1,
        last-activity: stacks-block-height
      })
    )
    
    (increment-artifact-count)
    (ok artifact-id)
  )
)

;; Update artifact metadata (owner only)
(define-public (update-artifact-metadata
    (artifact-id uint)
    (title (string-ascii 100))
    (description (string-ascii 500))
  )
  (let (
    (artifact (unwrap! (map-get? artifacts artifact-id) ERR_ARTIFACT_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get owner artifact)) ERR_UNAUTHORIZED)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    
    (map-set artifacts artifact-id (merge artifact {
      title: title,
      description: description
    }))
    (ok true)
  )
)

;; Create a new collection
(define-public (create-collection
    (name (string-ascii 100))
    (description (string-ascii 300))
    (category uint)
    (public bool)
  )
  (let (
    (collection-id (+ (var-get total-collections) u1))
  )
    (asserts! (is-valid-category category) ERR_INVALID_INPUT)
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    
    (map-set collections collection-id {
      collection-id: collection-id,
      name: name,
      description: description,
      curator: tx-sender,
      category: category,
      creation-date: stacks-block-height,
      artifact-count: u0,
      public: public
    })
    
    (increment-collection-count)
    (ok collection-id)
  )
)

;; Add artifact to collection
(define-public (add-artifact-to-collection (artifact-id uint) (collection-id uint))
  (let (
    (artifact (unwrap! (map-get? artifacts artifact-id) ERR_ARTIFACT_NOT_FOUND))
    (collection (unwrap! (map-get? collections collection-id) ERR_COLLECTION_NOT_FOUND))
  )
    (asserts! (or (is-eq tx-sender (get curator collection)) (is-eq tx-sender (get owner artifact))) ERR_UNAUTHORIZED)
    
    ;; Check if relationship already exists
    (asserts! (is-none (map-get? artifact-collections { artifact-id: artifact-id, collection-id: collection-id })) ERR_ARTIFACT_ALREADY_EXISTS)
    
    ;; Add artifact to collection
    (map-set artifact-collections { artifact-id: artifact-id, collection-id: collection-id } {
      added-date: stacks-block-height,
      added-by: tx-sender
    })
    
    ;; Update collection artifact count
    (map-set collections collection-id (merge collection {
      artifact-count: (+ (get artifact-count collection) u1)
    }))
    
    (ok true)
  )
)

;; Create a new exhibition
(define-public (create-exhibition
    (title (string-ascii 100))
    (description (string-ascii 300))
    (start-date uint)
    (end-date uint)
    (max-artifacts uint)
  )
  (let (
    (exhibition-id (+ (var-get total-exhibitions) u1))
  )
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    (asserts! (> end-date start-date) ERR_INVALID_INPUT)
    (asserts! (> max-artifacts u0) ERR_INVALID_INPUT)
    (asserts! (>= (stx-get-balance tx-sender) EXHIBITION_CREATION_FEE) ERR_INSUFFICIENT_FUNDS)
    
    ;; Transfer exhibition creation fee
    (try! (stx-transfer? EXHIBITION_CREATION_FEE tx-sender (as-contract tx-sender)))
    
    (map-set exhibitions exhibition-id {
      exhibition-id: exhibition-id,
      title: title,
      description: description,
      curator: tx-sender,
      start-date: start-date,
      end-date: end-date,
      creation-date: stacks-block-height,
      artifact-count: u0,
      max-artifacts: max-artifacts,
      featured: false
    })
    
    (increment-exhibition-count)
    (ok exhibition-id)
  )
)

;; Add artifact to exhibition
(define-public (add-artifact-to-exhibition 
    (artifact-id uint) 
    (exhibition-id uint)
    (display-order uint)
  )
  (let (
    (artifact (unwrap! (map-get? artifacts artifact-id) ERR_ARTIFACT_NOT_FOUND))
    (exhibition (unwrap! (map-get? exhibitions exhibition-id) ERR_EXHIBITION_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get curator exhibition)) ERR_UNAUTHORIZED)
    (asserts! (< (get artifact-count exhibition) (get max-artifacts exhibition)) ERR_EXHIBITION_FULL)
    (asserts! (> (get end-date exhibition) stacks-block-height) ERR_EXHIBITION_EXPIRED)
    
    ;; Check if relationship already exists
    (asserts! (is-none (map-get? artifact-exhibitions { artifact-id: artifact-id, exhibition-id: exhibition-id })) ERR_ARTIFACT_ALREADY_EXISTS)
    
    ;; Add artifact to exhibition
    (map-set artifact-exhibitions { artifact-id: artifact-id, exhibition-id: exhibition-id } {
      added-date: stacks-block-height,
      display-order: display-order
    })
    
    ;; Update exhibition artifact count
    (map-set exhibitions exhibition-id (merge exhibition {
      artifact-count: (+ (get artifact-count exhibition) u1)
    }))
    
    (ok true)
  )
)

;; Transfer artifact ownership
(define-public (transfer-artifact (artifact-id uint) (new-owner principal))
  (let (
    (artifact (unwrap! (map-get? artifacts artifact-id) ERR_ARTIFACT_NOT_FOUND))
    (provenance (unwrap! (map-get? artifact-provenance artifact-id) ERR_ARTIFACT_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get owner artifact)) ERR_UNAUTHORIZED)
    
    ;; Update artifact ownership
    (map-set artifacts artifact-id (merge artifact {
      owner: new-owner
    }))
    
    ;; Update provenance
    (map-set artifact-provenance artifact-id (merge provenance {
      previous-owners: (unwrap! (as-max-len? (append (get previous-owners provenance) new-owner) u10) ERR_INVALID_INPUT),
      transfer-history: (unwrap! (as-max-len? (append (get transfer-history provenance) stacks-block-height) u10) ERR_INVALID_INPUT)
    }))
    
    ;; Update user statistics
    (match (map-get? user-artifacts tx-sender)
      current-owner
        (map-set user-artifacts tx-sender (merge current-owner {
          owned-count: (- (get owned-count current-owner) u1),
          last-activity: stacks-block-height
        }))
      false
    )
    
    (match (map-get? user-artifacts new-owner)
      new-user
        (map-set user-artifacts new-owner (merge new-user {
          owned-count: (+ (get owned-count new-user) u1),
          last-activity: stacks-block-height
        }))
      (map-set user-artifacts new-owner {
        owned-count: u1,
        created-count: u0,
        last-activity: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Admin functions
(define-public (verify-artifact (artifact-id uint))
  (let (
    (artifact (unwrap! (map-get? artifacts artifact-id) ERR_ARTIFACT_NOT_FOUND))
  )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (map-set artifacts artifact-id (merge artifact {
      verified: true
    }))
    (ok true)
  )
)

(define-public (feature-artifact (artifact-id uint))
  (let (
    (artifact (unwrap! (map-get? artifacts artifact-id) ERR_ARTIFACT_NOT_FOUND))
  )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (map-set artifacts artifact-id (merge artifact {
      featured: true
    }))
    (ok true)
  )
)

(define-public (feature-exhibition (exhibition-id uint))
  (let (
    (exhibition (unwrap! (map-get? exhibitions exhibition-id) ERR_EXHIBITION_NOT_FOUND))
  )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (map-set exhibitions exhibition-id (merge exhibition {
      featured: true
    }))
    (ok true)
  )
)

(define-public (toggle-registration)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set registration-enabled (not (var-get registration-enabled)))
    (ok (var-get registration-enabled))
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
(define-read-only (get-artifact-info (artifact-id uint))
  (map-get? artifacts artifact-id)
)

(define-read-only (get-collection-info (collection-id uint))
  (map-get? collections collection-id)
)

(define-read-only (get-exhibition-info (exhibition-id uint))
  (map-get? exhibitions exhibition-id)
)

(define-read-only (get-artifact-provenance (artifact-id uint))
  (map-get? artifact-provenance artifact-id)
)

(define-read-only (get-user-artifacts (user principal))
  (map-get? user-artifacts user)
)

(define-read-only (get-artifact-collection-relationship (artifact-id uint) (collection-id uint))
  (map-get? artifact-collections { artifact-id: artifact-id, collection-id: collection-id })
)

(define-read-only (get-artifact-exhibition-relationship (artifact-id uint) (exhibition-id uint))
  (map-get? artifact-exhibitions { artifact-id: artifact-id, exhibition-id: exhibition-id })
)

(define-read-only (get-category-name (category-id uint))
  (map-get? collection-categories category-id)
)

(define-read-only (get-contract-info)
  {
    owner: (var-get contract-owner),
    total-artifacts: (var-get total-artifacts),
    total-collections: (var-get total-collections),
    total-exhibitions: (var-get total-exhibitions),
    registration-enabled: (var-get registration-enabled),
    artifact-fee: ARTIFACT_REGISTRATION_FEE,
    exhibition-fee: EXHIBITION_CREATION_FEE
  }
)

;; title: collection-manager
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


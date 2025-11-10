;; Heritage Archive System Contract
;; Manages digital artifact cataloging, virtual exhibitions, cultural storytelling, and access control

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-verified (err u105))
(define-constant err-access-denied (err u106))
(define-constant err-invalid-data (err u107))

;; Artifact types
(define-constant type-physical u1)
(define-constant type-document u2)
(define-constant type-oral-history u3)
(define-constant type-tradition u4)
(define-constant type-digital u5)

;; Access levels
(define-constant access-public u1)
(define-constant access-restricted u2)
(define-constant access-private u3)

;; Status constants
(define-constant status-pending u1)
(define-constant status-verified u2)
(define-constant status-published u3)
(define-constant status-archived u4)

;; Data Variables
(define-data-var next-artifact-id uint u1)
(define-data-var next-exhibition-id uint u1)
(define-data-var next-story-id uint u1)
(define-data-var next-contributor-id uint u1)

;; Data Maps
(define-map artifacts
  uint
  {
    artifact-id: uint,
    name: (string-ascii 200),
    description: (string-ascii 500),
    artifact-type: uint,
    origin-location: (string-ascii 200),
    time-period: (string-ascii 100),
    contributor: principal,
    curator: (optional principal),
    digital-hash: (string-ascii 64),
    metadata-uri: (string-ascii 256),
    status: uint,
    access-level: uint,
    created-at: uint,
    verified-at: uint,
    view-count: uint
  }
)

(define-map exhibitions
  uint
  {
    exhibition-id: uint,
    title: (string-ascii 200),
    description: (string-ascii 500),
    curator: principal,
    theme: (string-ascii 100),
    access-level: uint,
    artifact-count: uint,
    created-at: uint,
    start-date: uint,
    end-date: uint,
    featured: bool
  }
)

(define-map exhibition-artifacts
  { exhibition-id: uint, artifact-id: uint }
  {
    display-order: uint,
    added-at: uint,
    curator-notes: (string-ascii 300)
  }
)

(define-map cultural-stories
  uint
  {
    story-id: uint,
    title: (string-ascii 200),
    narrative: (string-ascii 1000),
    storyteller: principal,
    language: (string-ascii 50),
    cultural-group: (string-ascii 100),
    related-artifact: (optional uint),
    audio-uri: (optional (string-ascii 256)),
    verified: bool,
    created-at: uint,
    preservation-priority: uint
  }
)

(define-map contributors
  principal
  {
    contributor-id: uint,
    name: (string-ascii 100),
    role: (string-ascii 50),
    expertise: (string-ascii 200),
    verified-expert: bool,
    contributions: uint,
    reputation-score: uint,
    joined-at: uint
  }
)

(define-map access-permissions
  { artifact-id: uint, user: principal }
  {
    granted-by: principal,
    granted-at: uint,
    access-reason: (string-ascii 200)
  }
)

(define-map artifact-provenance
  { artifact-id: uint, sequence: uint }
  {
    event-type: (string-ascii 50),
    description: (string-ascii 300),
    recorded-by: principal,
    recorded-at: uint,
    documentation-uri: (optional (string-ascii 256))
  }
)

;; Private Functions
(define-private (increment-view-count (artifact-id uint))
  (match (map-get? artifacts artifact-id)
    artifact
      (begin
        (map-set artifacts artifact-id
          (merge artifact { view-count: (+ (get view-count artifact) u1) }))
        true
      )
    false
  )
)

(define-private (can-access-artifact (artifact-id uint) (user principal))
  (match (map-get? artifacts artifact-id)
    artifact
      (let
        (
          (access-level (get access-level artifact))
        )
        (or
          (is-eq access-level access-public)
          (is-eq user (get contributor artifact))
          (is-some (map-get? access-permissions { artifact-id: artifact-id, user: user }))
        )
      )
    false
  )
)

;; Public Functions - Contributor Management
(define-public (register-contributor (name (string-ascii 100)) (role (string-ascii 50)) (expertise (string-ascii 200)))
  (let
    (
      (contributor-id (var-get next-contributor-id))
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? contributors caller)) err-already-exists)
    
    (map-set contributors caller {
      contributor-id: contributor-id,
      name: name,
      role: role,
      expertise: expertise,
      verified-expert: false,
      contributions: u0,
      reputation-score: u0,
      joined-at: stacks-block-height
    })
    
    (var-set next-contributor-id (+ contributor-id u1))
    (ok contributor-id)
  )
)

(define-public (verify-expert (contributor principal))
  (let
    (
      (contributor-data (unwrap! (map-get? contributors contributor) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set contributors contributor
      (merge contributor-data { verified-expert: true }))
    (ok true)
  )
)

;; Public Functions - Artifact Management
(define-public (submit-artifact (name (string-ascii 200)) (description (string-ascii 500))
                                (artifact-type uint) (origin (string-ascii 200))
                                (time-period (string-ascii 100)) (digital-hash (string-ascii 64))
                                (metadata-uri (string-ascii 256)) (access-level uint))
  (let
    (
      (artifact-id (var-get next-artifact-id))
      (caller tx-sender)
      (contributor-data (unwrap! (map-get? contributors caller) err-not-found))
    )
    (asserts! (> (len name) u0) err-invalid-data)
    (asserts! (> (len digital-hash) u0) err-invalid-data)
    
    (map-set artifacts artifact-id {
      artifact-id: artifact-id,
      name: name,
      description: description,
      artifact-type: artifact-type,
      origin-location: origin,
      time-period: time-period,
      contributor: caller,
      curator: none,
      digital-hash: digital-hash,
      metadata-uri: metadata-uri,
      status: status-pending,
      access-level: access-level,
      created-at: stacks-block-height,
      verified-at: u0,
      view-count: u0
    })
    
    (map-set contributors caller
      (merge contributor-data {
        contributions: (+ (get contributions contributor-data) u1)
      }))
    
    (var-set next-artifact-id (+ artifact-id u1))
    (ok artifact-id)
  )
)

(define-public (verify-artifact (artifact-id uint))
  (let
    (
      (artifact (unwrap! (map-get? artifacts artifact-id) err-not-found))
      (caller tx-sender)
      (contributor-data (unwrap! (map-get? contributors caller) err-not-found))
    )
    (asserts! (get verified-expert contributor-data) err-unauthorized)
    
    (map-set artifacts artifact-id
      (merge artifact {
        status: status-verified,
        curator: (some caller),
        verified-at: stacks-block-height
      }))
    (ok true)
  )
)

(define-public (publish-artifact (artifact-id uint))
  (let
    (
      (artifact (unwrap! (map-get? artifacts artifact-id) err-not-found))
    )
    (asserts! (is-eq (get status artifact) status-verified) err-invalid-status)
    (asserts! (or (is-eq tx-sender (get contributor artifact))
                  (is-eq (some tx-sender) (get curator artifact))) err-unauthorized)
    
    (map-set artifacts artifact-id
      (merge artifact { status: status-published }))
    (ok true)
  )
)

(define-public (add-provenance-record (artifact-id uint) (sequence uint) (event-type (string-ascii 50))
                                      (description (string-ascii 300)) (doc-uri (optional (string-ascii 256))))
  (let
    (
      (artifact (unwrap! (map-get? artifacts artifact-id) err-not-found))
      (caller tx-sender)
    )
    (asserts! (or (is-eq caller (get contributor artifact))
                  (is-eq (some caller) (get curator artifact))) err-unauthorized)
    
    (map-set artifact-provenance { artifact-id: artifact-id, sequence: sequence } {
      event-type: event-type,
      description: description,
      recorded-by: caller,
      recorded-at: stacks-block-height,
      documentation-uri: doc-uri
    })
    (ok true)
  )
)

;; Public Functions - Exhibition Management
(define-public (create-exhibition (title (string-ascii 200)) (description (string-ascii 500))
                                  (theme (string-ascii 100)) (access-level uint)
                                  (start-date uint) (end-date uint))
  (let
    (
      (exhibition-id (var-get next-exhibition-id))
      (caller tx-sender)
      (contributor-data (unwrap! (map-get? contributors caller) err-not-found))
    )
    (asserts! (get verified-expert contributor-data) err-unauthorized)
    (asserts! (> (len title) u0) err-invalid-data)
    
    (map-set exhibitions exhibition-id {
      exhibition-id: exhibition-id,
      title: title,
      description: description,
      curator: caller,
      theme: theme,
      access-level: access-level,
      artifact-count: u0,
      created-at: stacks-block-height,
      start-date: start-date,
      end-date: end-date,
      featured: false
    })
    
    (var-set next-exhibition-id (+ exhibition-id u1))
    (ok exhibition-id)
  )
)

(define-public (add-to-exhibition (exhibition-id uint) (artifact-id uint) (display-order uint) (notes (string-ascii 300)))
  (let
    (
      (exhibition (unwrap! (map-get? exhibitions exhibition-id) err-not-found))
      (artifact (unwrap! (map-get? artifacts artifact-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get curator exhibition)) err-unauthorized)
    (asserts! (is-eq (get status artifact) status-published) err-invalid-status)
    
    (map-set exhibition-artifacts { exhibition-id: exhibition-id, artifact-id: artifact-id } {
      display-order: display-order,
      added-at: stacks-block-height,
      curator-notes: notes
    })
    
    (map-set exhibitions exhibition-id
      (merge exhibition {
        artifact-count: (+ (get artifact-count exhibition) u1)
      }))
    (ok true)
  )
)

;; Public Functions - Cultural Stories
(define-public (submit-story (title (string-ascii 200)) (narrative (string-ascii 1000))
                            (language (string-ascii 50)) (cultural-group (string-ascii 100))
                            (related-artifact (optional uint)) (audio-uri (optional (string-ascii 256)))
                            (priority uint))
  (let
    (
      (story-id (var-get next-story-id))
      (caller tx-sender)
    )
    (unwrap! (map-get? contributors caller) err-not-found)
    (asserts! (> (len title) u0) err-invalid-data)
    (asserts! (> (len narrative) u0) err-invalid-data)
    
    (map-set cultural-stories story-id {
      story-id: story-id,
      title: title,
      narrative: narrative,
      storyteller: caller,
      language: language,
      cultural-group: cultural-group,
      related-artifact: related-artifact,
      audio-uri: audio-uri,
      verified: false,
      created-at: stacks-block-height,
      preservation-priority: priority
    })
    
    (var-set next-story-id (+ story-id u1))
    (ok story-id)
  )
)

(define-public (verify-story (story-id uint))
  (let
    (
      (story (unwrap! (map-get? cultural-stories story-id) err-not-found))
      (caller tx-sender)
      (contributor-data (unwrap! (map-get? contributors caller) err-not-found))
    )
    (asserts! (get verified-expert contributor-data) err-unauthorized)
    
    (map-set cultural-stories story-id
      (merge story { verified: true }))
    (ok true)
  )
)

;; Public Functions - Access Control
(define-public (grant-access (artifact-id uint) (user principal) (reason (string-ascii 200)))
  (let
    (
      (artifact (unwrap! (map-get? artifacts artifact-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get contributor artifact))
                  (is-eq (some tx-sender) (get curator artifact))) err-unauthorized)
    
    (map-set access-permissions { artifact-id: artifact-id, user: user } {
      granted-by: tx-sender,
      granted-at: stacks-block-height,
      access-reason: reason
    })
    (ok true)
  )
)

(define-public (view-artifact (artifact-id uint))
  (let
    (
      (artifact (unwrap! (map-get? artifacts artifact-id) err-not-found))
    )
    (asserts! (can-access-artifact artifact-id tx-sender) err-access-denied)
    (increment-view-count artifact-id)
    (ok artifact)
  )
)

;; Read-only Functions
(define-read-only (get-artifact (artifact-id uint))
  (map-get? artifacts artifact-id)
)

(define-read-only (get-exhibition (exhibition-id uint))
  (map-get? exhibitions exhibition-id)
)

(define-read-only (get-story (story-id uint))
  (map-get? cultural-stories story-id)
)

(define-read-only (get-contributor (contributor principal))
  (map-get? contributors contributor)
)

(define-read-only (get-provenance-record (artifact-id uint) (sequence uint))
  (map-get? artifact-provenance { artifact-id: artifact-id, sequence: sequence })
)

(define-read-only (get-exhibition-artifact (exhibition-id uint) (artifact-id uint))
  (map-get? exhibition-artifacts { exhibition-id: exhibition-id, artifact-id: artifact-id })
)

(define-read-only (check-access (artifact-id uint) (user principal))
  (ok (can-access-artifact artifact-id user))
)

;; title: heritage-archive-system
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


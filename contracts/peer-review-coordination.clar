;; title: peer-review-coordination
;; version: 1.0.0
;; summary: Manages peer review process for scientific papers
;; description: Coordinates the review of submitted papers, matches reviewers, and manages the review process

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PAPER-NOT-FOUND (err u101))
(define-constant ERR-REVIEWER-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-SUBMITTED (err u103))
(define-constant ERR-ALREADY-REVIEWED (err u104))
(define-constant ERR-INVALID-STATUS (err u105))
(define-constant ERR-INVALID-RATING (err u106))
(define-constant ERR-NOT-ENOUGH-TOKENS (err u107))
(define-constant ERR-REVIEW-NOT-FOUND (err u108))

;; Status constants
(define-constant STATUS-SUBMITTED u1)
(define-constant STATUS-UNDER-REVIEW u2)
(define-constant STATUS-ACCEPTED u3)
(define-constant STATUS-REJECTED u4)
(define-constant STATUS-REVISION-REQUESTED u5)

;; Review type constants
(define-constant REVIEW-TYPE-OPEN u1)
(define-constant REVIEW-TYPE-DOUBLE-BLIND u2)
(define-constant REVIEW-TYPE-SINGLE-BLIND u3)

;; Token definitions - for reviewer rewards
(define-fungible-token review-token)

;; Initial token supply
(define-constant INITIAL-TOKEN-SUPPLY u10000000)

;; Data vars
(define-data-var next-paper-id uint u1)
(define-data-var next-review-id uint u1)
(define-data-var admin principal tx-sender)
(define-data-var token-per-review uint u10) ;; tokens rewarded for each review

;; Data maps
;; Map to store scientific papers
(define-map papers 
  { paper-id: uint }
  {
    title: (string-ascii 100),
    abstract: (string-ascii 500),
    author: principal,
    status: uint,
    ipfs-hash: (string-ascii 50),
    review-type: uint,
    submission-time: uint,
    required-reviews: uint,
    completed-reviews: uint
  }
)

;; Map to store paper reviewers
(define-map paper-reviewers
  { paper-id: uint, reviewer: principal }
  { assigned: bool }
)

;; Map to store researcher profiles
(define-map researcher-profiles
  { researcher: principal }
  {
    expertise: (list 5 (string-ascii 20)),
    reputation-score: uint,
    reviews-completed: uint,
    papers-published: uint
  }
)

;; Map to store reviews
(define-map reviews
  { review-id: uint }
  {
    paper-id: uint,
    reviewer: principal,
    rating: uint,
    comments: (string-ascii 1000),
    timestamp: uint,
    rewarded: bool
  }
)

;; Initialize contract and mint initial tokens
(begin
  (try! (ft-mint? review-token INITIAL-TOKEN-SUPPLY tx-sender))
)

;; Public functions

;; Submit a new paper for review
(define-public (submit-paper (title (string-ascii 100)) 
                           (abstract (string-ascii 500)) 
                           (ipfs-hash (string-ascii 50))
                           (review-type uint)
                           (required-reviews uint))
  (let 
    (
      (paper-id (var-get next-paper-id))
      (researcher-exists (is-some (map-get? researcher-profiles {researcher: tx-sender})))
    )
    ;; Create researcher profile if it doesn't exist
    (if (not researcher-exists)
      (begin 
        (map-set researcher-profiles
          {researcher: tx-sender}
          {
            expertise: (list),
            reputation-score: u0,
            reviews-completed: u0,
            papers-published: u0
          }
        )
        true
      )
      true
    )
    
    ;; Check that the review type is valid
    (asserts! (or 
                (is-eq review-type REVIEW-TYPE-OPEN) 
                (is-eq review-type REVIEW-TYPE-DOUBLE-BLIND)
                (is-eq review-type REVIEW-TYPE-SINGLE-BLIND))
              ERR-INVALID-STATUS)
    
    ;; Insert the paper into the map
    (map-set papers 
      { paper-id: paper-id }
      {
        title: title,
        abstract: abstract,
        author: tx-sender,
        status: STATUS-SUBMITTED,
        ipfs-hash: ipfs-hash,
        review-type: review-type,
        submission-time: u0,
        required-reviews: required-reviews,
        completed-reviews: u0
      }
    )
    
    ;; Update researcher profile
    (if (is-some (map-get? researcher-profiles {researcher: tx-sender}))
      (let
        ((profile (unwrap-panic (map-get? researcher-profiles {researcher: tx-sender}))))
        (map-set researcher-profiles
          {researcher: tx-sender}
          (merge profile {papers-published: (+ (get papers-published profile) u1)}))
      )
      false
    )
    
    ;; Increment the paper ID counter
    (var-set next-paper-id (+ paper-id u1))
    
    ;; Return the paper ID
    (ok paper-id)
  )
)

;; Assign a reviewer to a paper
(define-public (assign-reviewer (paper-id uint) (reviewer principal))
  (let 
    (
      (paper-option (map-get? papers {paper-id: paper-id}))
    )
    ;; Make sure the paper exists
    (asserts! (is-some paper-option) ERR-PAPER-NOT-FOUND)
    
    ;; Make sure the reviewer has a profile
    (asserts! (is-some (map-get? researcher-profiles {researcher: reviewer})) ERR-REVIEWER-NOT-FOUND)
    
    ;; Check that sender is admin or paper author
    (asserts! (or 
                (is-eq tx-sender (var-get admin)) 
                (is-eq tx-sender (get author (unwrap-panic paper-option))))
              ERR-NOT-AUTHORIZED)
    
    ;; Check that the reviewer hasn't been assigned already
    (asserts! (is-none (map-get? paper-reviewers {paper-id: paper-id, reviewer: reviewer})) ERR-ALREADY-REVIEWED)
    
    ;; Check that reviewer is not the author
    (asserts! (not (is-eq reviewer (get author (unwrap-panic paper-option)))) ERR-NOT-AUTHORIZED)
    
    ;; Assign the reviewer
    (map-set paper-reviewers 
      {paper-id: paper-id, reviewer: reviewer}
      {assigned: true}
    )
    
    ;; Update paper status to under review if it was just submitted
    (if (is-some (map-get? papers {paper-id: paper-id}))
      (let
        ((paper (unwrap-panic (map-get? papers {paper-id: paper-id}))))
        (if (is-eq (get status paper) STATUS-SUBMITTED)
          (map-set papers
            {paper-id: paper-id}
            (merge paper {status: STATUS-UNDER-REVIEW}))
          true
        )
      )
      false
    )
    
    (ok true)
  )
)

;; Submit a review for a paper
(define-public (submit-review (paper-id uint) (rating uint) (comments (string-ascii 1000)))
  (let 
    (
      (review-id (var-get next-review-id))
      (paper-option (map-get? papers {paper-id: paper-id}))
      (reviewer-assigned-option (map-get? paper-reviewers {paper-id: paper-id, reviewer: tx-sender}))
    )
    ;; Make sure the paper exists
    (asserts! (is-some paper-option) ERR-PAPER-NOT-FOUND)
    
    ;; Make sure the reviewer is assigned to this paper
    (asserts! (and 
                (is-some reviewer-assigned-option) 
                (get assigned (unwrap-panic reviewer-assigned-option)))
              ERR-NOT-AUTHORIZED)
    
    ;; Verify rating is between 1 and 10
    (asserts! (and (>= rating u1) (<= rating u10)) ERR-INVALID-RATING)
    
    ;; Store the review
    (map-set reviews 
      {review-id: review-id}
      {
        paper-id: paper-id,
        reviewer: tx-sender,
        rating: rating,
        comments: comments,
        timestamp: u0,
        rewarded: false
      }
    )
    
    ;; Update completed reviews count
    (if (is-some (map-get? papers {paper-id: paper-id}))
      (let
        ((paper (unwrap-panic (map-get? papers {paper-id: paper-id}))))
        (map-set papers
          {paper-id: paper-id}
          (merge paper {completed-reviews: (+ (get completed-reviews paper) u1)}))
      )
      false
    )
    
    ;; Update researcher profile review count
    (if (is-some (map-get? researcher-profiles {researcher: tx-sender}))
      (let
        ((profile (unwrap-panic (map-get? researcher-profiles {researcher: tx-sender}))))
        (map-set researcher-profiles
          {researcher: tx-sender}
          (merge profile {reviews-completed: (+ (get reviews-completed profile) u1)}))
      )
      false
    )
    
    ;; Reward the reviewer with tokens
    (try! (reward-reviewer tx-sender))
    
    ;; Increment the review ID counter
    (var-set next-review-id (+ review-id u1))
    
    ;; Return the review ID
    (ok review-id)
  )
)

;; Reward a reviewer with tokens
(define-public (reward-reviewer (reviewer principal))
  (begin
    ;; Transfer tokens to the reviewer
    (try! (ft-transfer? review-token (var-get token-per-review) (var-get admin) reviewer))
    (ok true)
  )
)

;; Create or update a researcher profile
(define-public (create-researcher-profile (expertise (list 5 (string-ascii 20))) (reputation-score uint))
  (begin
    (map-set researcher-profiles
      {researcher: tx-sender}
      {
        expertise: expertise,
        reputation-score: reputation-score,
        reviews-completed: u0,
        papers-published: u0
      }
    )
    (ok true)
  )
)

;; Update a paper's status
(define-public (update-paper-status (paper-id uint) (new-status uint))
  (let 
    (
      (paper-option (map-get? papers {paper-id: paper-id}))
    )
    ;; Make sure the paper exists
    (asserts! (is-some paper-option) ERR-PAPER-NOT-FOUND)
    
    ;; Check that sender is admin
    (asserts! (is-eq tx-sender (var-get admin)) ERR-NOT-AUTHORIZED)
    
    ;; Check that the status is valid
    (asserts! (or 
                (is-eq new-status STATUS-SUBMITTED)
                (is-eq new-status STATUS-UNDER-REVIEW)
                (is-eq new-status STATUS-ACCEPTED)
                (is-eq new-status STATUS-REJECTED)
                (is-eq new-status STATUS-REVISION-REQUESTED))
              ERR-INVALID-STATUS)
    
    ;; Update the paper status
    (map-set papers 
      {paper-id: paper-id}
      (merge (unwrap-panic paper-option) {status: new-status})
    )
    
    (ok true)
  )
)

;; Read only functions

;; Get paper details
(define-read-only (get-paper (paper-id uint))
  (map-get? papers {paper-id: paper-id})
)

;; Get review details
(define-read-only (get-review (review-id uint))
  (map-get? reviews {review-id: review-id})
)

;; Get researcher profile
(define-read-only (get-researcher-profile (researcher principal))
  (map-get? researcher-profiles {researcher: researcher})
)

;; Check if a reviewer is assigned to a paper
(define-read-only (is-reviewer-assigned (paper-id uint) (reviewer principal))
  (match (map-get? paper-reviewers {paper-id: paper-id, reviewer: reviewer})
    assigned (get assigned assigned)
    false
  )
)

;; Check if a researcher profile exists
(define-read-only (get-researcher-exists (researcher principal))
  (is-some (map-get? researcher-profiles {researcher: researcher}))
)

;; Get the current paper ID counter
(define-read-only (get-next-paper-id)
  (var-get next-paper-id)
)

;; Get the current review ID counter
(define-read-only (get-next-review-id)
  (var-get next-review-id)
)

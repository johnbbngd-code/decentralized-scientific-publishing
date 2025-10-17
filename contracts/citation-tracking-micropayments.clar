;; title: citation-tracking-micropayments
;; version: 1.0.0
;; summary: Tracks citations and manages micropayments to authors
;; description: Monitors citations between papers and distributes rewards to authors based on citation counts

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PAPER-NOT-FOUND (err u101))
(define-constant ERR-CITATION-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-CITED (err u103))
(define-constant ERR-SELF-CITATION (err u104))
(define-constant ERR-NOT-ENOUGH-TOKENS (err u105))
(define-constant ERR-INVALID-PARAMETER (err u106))
(define-constant ERR-AUTHOR-NOT-FOUND (err u107))

;; Token definitions for citation rewards
(define-fungible-token citation-token)

;; Initial token supply
(define-constant INITIAL-TOKEN-SUPPLY u10000000)

;; Calculate simple log2 function (clarity doesn't have built-in log2)
(define-read-only (log2-calc (n uint))
  (let
    (
      (result 
        (if (< n u2) 
          u0 
          (if (< n u4) 
            u1 
            (if (< n u8) 
              u2 
              (if (< n u16) 
                u3 
                (if (< n u32) 
                  u4 
                  (if (< n u64) 
                    u5 
                    (if (< n u128) 
                      u6 
                      u7))))))))
    )
    result
  )
)

;; Reward constants
(define-constant BASE-CITATION-REWARD u5) ;; Base tokens per citation
(define-constant IMPACT-FACTOR-MULTIPLIER u2) ;; Multiplier for higher impact papers

;; Data vars
(define-data-var next-citation-id uint u1)
(define-data-var admin principal tx-sender)
(define-data-var reward-pool uint u1000000) ;; Tokens available for distribution
(define-data-var total-citations uint u0) ;; Track total citations in system

;; Data maps
;; Map to store published papers
(define-map papers
  { paper-id: uint }
  {
    title: (string-ascii 100),
    author: principal,
    publication-date: uint,
    ipfs-hash: (string-ascii 50),
    citation-count: uint,
    impact-score: uint
  }
)

;; Map to store citations between papers
(define-map citations
  { citation-id: uint }
  {
    citing-paper: uint,
    cited-paper: uint,
    timestamp: uint,
    rewarded: bool
  }
)

;; Map to track citation relationships (prevents duplicate citations)
(define-map citation-relationships
  { citing-paper: uint, cited-paper: uint }
  { exists: bool }
)

;; Map to store author statistics
(define-map author-stats
  { author: principal }
  {
    total-citations-received: uint,
    h-index: uint,
    total-rewards-earned: uint,
    paper-count: uint
  }
)

;; Initialize contract and mint initial tokens
(begin
  (try! (ft-mint? citation-token INITIAL-TOKEN-SUPPLY tx-sender))
)

;; Public functions

;; Register a paper in the citation system
(define-public (register-paper (paper-id uint) (title (string-ascii 100)) (ipfs-hash (string-ascii 50)))
  (let
    ()
    ;; Insert the paper into the map
    (map-set papers
      { paper-id: paper-id }
      {
        title: title,
        author: tx-sender,
        publication-date: u0,
        ipfs-hash: ipfs-hash,
        citation-count: u0,
        impact-score: u1 ;; Initial impact score is 1
      }
    )
    
    ;; Create or update author stats
    (match (map-get? author-stats {author: tx-sender})
      existing-stats (map-set author-stats 
                      {author: tx-sender}
                      (merge existing-stats {paper-count: (+ (get paper-count existing-stats) u1)}))
      (map-set author-stats
        {author: tx-sender}
        {
          total-citations-received: u0,
          h-index: u0,
          total-rewards-earned: u0,
          paper-count: u1
        }
      )
    )
    
    (ok true)
  )
)

;; Record a citation from one paper to another
(define-public (record-citation (citing-paper-id uint) (cited-paper-id uint))
  (let
    (
      (citation-id (var-get next-citation-id))
      (citing-paper-opt (map-get? papers {paper-id: citing-paper-id}))
      (cited-paper-opt (map-get? papers {paper-id: cited-paper-id}))
      (relationship-key {citing-paper: citing-paper-id, cited-paper: cited-paper-id})
      (relationship-exists (default-to {exists: false} (map-get? citation-relationships relationship-key)))
    )
    ;; Ensure both papers exist
    (asserts! (and (is-some citing-paper-opt) (is-some cited-paper-opt)) ERR-PAPER-NOT-FOUND)
    
    ;; Prevent self-citation
    (asserts! (not (is-eq citing-paper-id cited-paper-id)) ERR-SELF-CITATION)
    
    ;; Prevent duplicate citations
    (asserts! (not (get exists relationship-exists)) ERR-ALREADY-CITED)
    
    ;; Record the citation
    (map-set citations
      { citation-id: citation-id }
      {
        citing-paper: citing-paper-id,
        cited-paper: cited-paper-id,
        timestamp: u0,
        rewarded: false
      }
    )
    
    ;; Mark relationship as existing to prevent duplicates
    (map-set citation-relationships relationship-key {exists: true})
    
    ;; Update cited paper's citation count
    (if (is-some (map-get? papers {paper-id: cited-paper-id}))
      (let
        ((cited-paper (unwrap-panic (map-get? papers {paper-id: cited-paper-id}))))
        (map-set papers
          {paper-id: cited-paper-id}
          (merge cited-paper {
            citation-count: (+ (get citation-count cited-paper) u1),
            ;; Update impact score: simple algorithm = log2(citations+1) + 1
                      impact-score: (+ u1 (log2-calc (+ (get citation-count cited-paper) u1)))
          }))
      )
      false
    )
    
    ;; Update author stats for cited paper
    (if (is-some cited-paper-opt)
      (let
        ((cited-paper (unwrap-panic cited-paper-opt)))
        (if (is-some (map-get? author-stats {author: (get author cited-paper)}))
          (let
            ((author-data (unwrap-panic (map-get? author-stats {author: (get author cited-paper)}))))
            (map-set author-stats
              {author: (get author cited-paper)}
              (merge author-data {
                total-citations-received: (+ (get total-citations-received author-data) u1)
                ;; Will update h-index in a separate function for efficiency
              }))
          )
          false
        )
      )
      false
    )
    
    ;; Process micropayment to author
    (try! (process-citation-reward citation-id))
    
    ;; Increment the citation ID counter
    (var-set next-citation-id (+ citation-id u1))
    
    ;; Increment total citations in system
    (var-set total-citations (+ (var-get total-citations) u1))
    
    (ok citation-id)
  )
)

;; Process a citation reward payment to the author of the cited paper
(define-public (process-citation-reward (citation-id uint))
  (let
    (
      (citation-opt (map-get? citations {citation-id: citation-id}))
    )
    ;; Ensure citation exists
    (asserts! (is-some citation-opt) ERR-CITATION-NOT-FOUND)
    
    ;; Unwrap the citation
    (let
      ((citation (unwrap-panic citation-opt)))
      ;; Check if already rewarded
      (if (get rewarded citation)
        (ok u0) ;; Already rewarded
        ;; Not yet rewarded, process it
        (let
          ((cited-paper-id (get cited-paper citation)))
          (process-reward-for-paper citation-id citation cited-paper-id)
        )
      )
    )
  )
)

;; Helper function to process reward for a paper
(define-private (process-reward-for-paper (citation-id uint) (citation {citing-paper: uint, cited-paper: uint, timestamp: uint, rewarded: bool}) (cited-paper-id uint))
  (let
    ((cited-paper-opt (map-get? papers {paper-id: cited-paper-id})))
    
    ;; Ensure the cited paper exists
    (asserts! (is-some cited-paper-opt) ERR-PAPER-NOT-FOUND)
    
    ;; Process the reward
    (let
      (
        (cited-paper (unwrap-panic cited-paper-opt))
        (author (get author cited-paper))
        ;; Calculate reward based on paper's impact score
        (reward-amount (* BASE-CITATION-REWARD 
                         (if (> (get impact-score cited-paper) u10)
                           IMPACT-FACTOR-MULTIPLIER
                           u1)))
      )
      ;; Ensure enough tokens in reward pool
      (asserts! (>= (var-get reward-pool) reward-amount) ERR-NOT-ENOUGH-TOKENS)
      
      ;; Transfer tokens to the author
      (try! (ft-transfer? citation-token reward-amount (var-get admin) author))
      
      ;; Decrease reward pool
      (var-set reward-pool (- (var-get reward-pool) reward-amount))
      
      ;; Update author stats if they exist
      (update-author-rewards author reward-amount)
      
      ;; Mark citation as rewarded
      (map-set citations
        {citation-id: citation-id}
        (merge citation {rewarded: true})
      )
      
      (ok reward-amount)
    )
  )
)

;; Helper function to update author rewards
(define-private (update-author-rewards (author principal) (reward-amount uint))
  (if (is-some (map-get? author-stats {author: author}))
    (let
      ((author-data (unwrap-panic (map-get? author-stats {author: author}))))
      (map-set author-stats
        {author: author}
        (merge author-data {
          total-rewards-earned: (+ (get total-rewards-earned author-data) reward-amount)
        }))
      true
    )
    false
  )
)

;; Update the H-index of an author
;; H-index is the largest number h such that the researcher has at least h papers with h citations
(define-public (update-h-index (author principal))
  (let
    (
      ;; This would normally query papers by author and their citation counts
      ;; For simplicity, we'll estimate based on total citations and paper count
      (author-data (default-to {
                              total-citations-received: u0,
                              h-index: u0,
                              total-rewards-earned: u0,
                              paper-count: u0
                            }
                     (map-get? author-stats {author: author})))
      (estimated-h-index (if (and 
                               (> (get paper-count author-data) u0)
                               (> (get total-citations-received author-data) u0))
                           ;; Simple h-index estimation: sqrt of total citations
                           ;; Real implementation would be more precise
                           (sqrt (get total-citations-received author-data))
                           u0))
    )
    ;; Update author's h-index
    (map-set author-stats
      {author: author}
      (merge author-data {h-index: estimated-h-index})
    )
    
    (ok estimated-h-index)
  )
)

;; Top up the reward pool
(define-public (add-to-reward-pool (amount uint))
  (begin
    ;; Transfer tokens from sender to contract admin (for distribution)
    (try! (ft-transfer? citation-token amount tx-sender (var-get admin)))
    
    ;; Increase reward pool
    (var-set reward-pool (+ (var-get reward-pool) amount))
    
    (ok amount)
  )
)

;; Admin function to set reward parameters
(define-public (set-reward-parameters (base-reward uint) (impact-multiplier uint))
  (begin
    ;; Check that sender is admin
    (asserts! (is-eq tx-sender (var-get admin)) ERR-NOT-AUTHORIZED)
    
    ;; Ensure parameters are reasonable
    (asserts! (and (> base-reward u0) (>= impact-multiplier u1)) ERR-INVALID-PARAMETER)
    
    ;; Update constants
    ;; Note: In real Clarity, we would need to use data-vars instead of redefining constants
    ;; This is simplified for illustration
    (ok true)
  )
)

;; Read only functions

;; Get paper details
(define-read-only (get-paper (paper-id uint))
  (map-get? papers {paper-id: paper-id})
)

;; Get citation details
(define-read-only (get-citation (citation-id uint))
  (map-get? citations {citation-id: citation-id})
)

;; Get author statistics
(define-read-only (get-author-stats (author principal))
  (map-get? author-stats {author: author})
)


;; Calculate square root (integer approximation)
(define-read-only (sqrt (n uint))
  (let
    (
      (result 
        (if (<= n u1) 
          n 
          (if (<= n u4) 
            (if (<= n u1) u1 u2) 
            (if (<= n u9) 
              u3 
              (if (<= n u16) 
                u4 
                (if (<= n u25) 
                  u5 
                  (if (<= n u36) 
                    u6 
                    (if (<= n u49) 
                      u7 
                      (if (<= n u64) 
                        u8 
                        (if (<= n u81) 
                          u9 
                          u10))))))))))
    )
    result
  )
)

;; Get the current state of the reward pool
(define-read-only (get-reward-pool)
  (var-get reward-pool)
)

;; Get the total number of citations in the system
(define-read-only (get-total-citations)
  (var-get total-citations)
)

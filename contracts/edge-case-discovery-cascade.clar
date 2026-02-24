;; Edge Case Discovery Cascade Contract
;; This contract tracks how simple tasks snowball into complex implementations
;; due to discovered edge cases and unforeseen complications.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-already-exists (err u203))
(define-constant err-ticket-completed (err u204))
(define-constant err-unauthorized (err u205))

;; Maximum edge cases per ticket (prevent spam)
(define-constant max-edge-cases-per-ticket u100)

;; Severity levels for edge cases
(define-constant severity-minor u1)
(define-constant severity-moderate u2)
(define-constant severity-major u3)
(define-constant severity-critical u4)

;; Data Variables
(define-data-var next-ticket-id uint u1)
(define-data-var next-edge-case-id uint u1)
(define-data-var total-tickets uint u0)
(define-data-var total-edge-cases uint u0)

;; Data Maps

;; Stores ticket information and scope tracking
(define-map tickets
  { ticket-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    initial-scope: (string-ascii 500),
    original-estimate: uint,
    current-estimate: uint,
    edge-case-count: uint,
    complexity-score: uint,
    cascade-multiplier: uint,
    status: (string-ascii 20),
    created-at: uint,
    completed-at: uint
  }
)

;; Stores individual edge case records
(define-map edge-cases
  { edge-case-id: uint }
  {
    ticket-id: uint,
    reporter: principal,
    description: (string-ascii 500),
    severity: uint,
    time-impact: uint,
    discovered-at: uint,
    resolved: bool
  }
)

;; Maps tickets to their edge cases
(define-map ticket-edge-cases
  { ticket-id: uint, edge-case-id: uint }
  { exists: bool }
)

;; Tracks edge case patterns by category
(define-map edge-case-patterns
  { category: (string-ascii 50) }
  {
    occurrence-count: uint,
    total-time-impact: uint,
    average-severity: uint,
    last-seen: uint
  }
)

;; Developer/reporter statistics
(define-map reporter-stats
  { reporter: principal }
  {
    edge-cases-reported: uint,
    tickets-created: uint,
    total-complexity-contributed: uint,
    accuracy-rating: uint
  }
)

;; Stores complexity triggers (common causes of scope creep)
(define-map complexity-triggers
  { trigger-name: (string-ascii 50) }
  {
    trigger-count: uint,
    average-multiplier: uint,
    total-tickets-affected: uint
  }
)

;; Private Functions

;; Calculate cascade multiplier based on edge case count and severity
(define-private (calculate-cascade-multiplier (edge-case-count uint) (total-severity uint))
  (let
    (
      ;; Base multiplier of 100 (1.0x)
      (base-multiplier u100)
      ;; Each edge case adds 10% (10 points)
      (count-factor (* edge-case-count u10))
      ;; Severity adds additional weight
      (severity-factor (* total-severity u5))
    )
    (+ base-multiplier count-factor severity-factor)
  )
)

;; Calculate complexity score
(define-private (calculate-complexity-score (edge-case-count uint) (cascade-multiplier uint))
  (/ (* edge-case-count cascade-multiplier) u100)
)

;; Update ticket complexity metrics
(define-private (update-ticket-complexity (ticket-id uint) (new-severity uint) (time-impact uint))
  (match (map-get? tickets { ticket-id: ticket-id })
    ticket
      (let
        (
          (new-edge-case-count (+ (get edge-case-count ticket) u1))
          (new-multiplier (calculate-cascade-multiplier new-edge-case-count new-severity))
          (new-complexity (calculate-complexity-score new-edge-case-count new-multiplier))
          (new-estimate (+ (get current-estimate ticket) time-impact))
        )
        (map-set tickets
          { ticket-id: ticket-id }
          (merge ticket {
            edge-case-count: new-edge-case-count,
            cascade-multiplier: new-multiplier,
            complexity-score: new-complexity,
            current-estimate: new-estimate
          })
        )
        true
      )
    false
  )
)

;; Read-Only Functions

;; Get ticket details
(define-read-only (get-ticket (ticket-id uint))
  (map-get? tickets { ticket-id: ticket-id })
)

;; Get edge case details
(define-read-only (get-edge-case (edge-case-id uint))
  (map-get? edge-cases { edge-case-id: edge-case-id })
)

;; Check if edge case belongs to ticket
(define-read-only (is-edge-case-in-ticket (ticket-id uint) (edge-case-id uint))
  (is-some (map-get? ticket-edge-cases { ticket-id: ticket-id, edge-case-id: edge-case-id }))
)

;; Get cascade multiplier for a ticket
(define-read-only (get-cascade-multiplier (ticket-id uint))
  (match (map-get? tickets { ticket-id: ticket-id })
    ticket (ok (get cascade-multiplier ticket))
    err-not-found
  )
)

;; Calculate scope inflation percentage
(define-read-only (get-scope-inflation (ticket-id uint))
  (match (map-get? tickets { ticket-id: ticket-id })
    ticket
      (let
        (
          (original (get original-estimate ticket))
          (current (get current-estimate ticket))
        )
        (if (> original u0)
          (ok (/ (* (- current original) u100) original))
          (ok u0)
        )
      )
    err-not-found
  )
)

;; Get edge case pattern data
(define-read-only (get-edge-case-pattern (category (string-ascii 50)))
  (map-get? edge-case-patterns { category: category })
)

;; Get reporter statistics
(define-read-only (get-reporter-stats (reporter principal))
  (map-get? reporter-stats { reporter: reporter })
)

;; Get complexity trigger data
(define-read-only (get-complexity-trigger (trigger-name (string-ascii 50)))
  (map-get? complexity-triggers { trigger-name: trigger-name })
)

;; Predict final estimate based on current cascade
(define-read-only (predict-final-estimate (ticket-id uint))
  (match (map-get? tickets { ticket-id: ticket-id })
    ticket
      (ok (/ (* (get original-estimate ticket) (get cascade-multiplier ticket)) u100))
    err-not-found
  )
)

;; Public Functions

;; Create a new ticket
(define-public (create-ticket 
  (title (string-ascii 100))
  (initial-scope (string-ascii 500))
  (original-estimate uint))
  (let
    (
      (ticket-id (var-get next-ticket-id))
    )
    (asserts! (> original-estimate u0) err-invalid-input)
    
    (map-set tickets
      { ticket-id: ticket-id }
      {
        creator: tx-sender,
        title: title,
        initial-scope: initial-scope,
        original-estimate: original-estimate,
        current-estimate: original-estimate,
        edge-case-count: u0,
        complexity-score: u0,
        cascade-multiplier: u100,
        status: "open",
        created-at: stacks-block-height,
        completed-at: u0
      }
    )
    
    ;; Update reporter stats
    (let
      (
        (current-stats (default-to
          { edge-cases-reported: u0,
            tickets-created: u0,
            total-complexity-contributed: u0,
            accuracy-rating: u100 }
          (map-get? reporter-stats { reporter: tx-sender })))
      )
      (map-set reporter-stats
        { reporter: tx-sender }
        (merge current-stats { tickets-created: (+ (get tickets-created current-stats) u1) })
      )
    )
    
    (var-set next-ticket-id (+ ticket-id u1))
    (var-set total-tickets (+ (var-get total-tickets) u1))
    
    (ok ticket-id)
  )
)

;; Add an edge case to a ticket
(define-public (add-edge-case
  (ticket-id uint)
  (description (string-ascii 500))
  (severity uint)
  (time-impact uint)
  (category (string-ascii 50)))
  (let
    (
      (edge-case-id (var-get next-edge-case-id))
      (ticket (unwrap! (map-get? tickets { ticket-id: ticket-id }) err-not-found))
    )
    ;; Validate inputs
    (asserts! (and (>= severity severity-minor) (<= severity severity-critical)) err-invalid-input)
    (asserts! (not (is-eq (get status ticket) "completed")) err-ticket-completed)
    (asserts! (< (get edge-case-count ticket) max-edge-cases-per-ticket) err-invalid-input)
    
    ;; Store edge case
    (map-set edge-cases
      { edge-case-id: edge-case-id }
      {
        ticket-id: ticket-id,
        reporter: tx-sender,
        description: description,
        severity: severity,
        time-impact: time-impact,
        discovered-at: stacks-block-height,
        resolved: false
      }
    )
    
    ;; Link edge case to ticket
    (map-set ticket-edge-cases
      { ticket-id: ticket-id, edge-case-id: edge-case-id }
      { exists: true }
    )
    
    ;; Update ticket complexity
    (update-ticket-complexity ticket-id severity time-impact)
    
    ;; Update edge case patterns
    (let
      (
        (current-pattern (default-to
          { occurrence-count: u0,
            total-time-impact: u0,
            average-severity: u0,
            last-seen: u0 }
          (map-get? edge-case-patterns { category: category })))
      )
      (map-set edge-case-patterns
        { category: category }
        {
          occurrence-count: (+ (get occurrence-count current-pattern) u1),
          total-time-impact: (+ (get total-time-impact current-pattern) time-impact),
          average-severity: (/ (+ (* (get average-severity current-pattern) (get occurrence-count current-pattern)) severity)
                              (+ (get occurrence-count current-pattern) u1)),
          last-seen: stacks-block-height
        }
      )
    )
    
    ;; Update reporter stats
    (let
      (
        (current-stats (default-to
          { edge-cases-reported: u0,
            tickets-created: u0,
            total-complexity-contributed: u0,
            accuracy-rating: u100 }
          (map-get? reporter-stats { reporter: tx-sender })))
      )
      (map-set reporter-stats
        { reporter: tx-sender }
        (merge current-stats {
          edge-cases-reported: (+ (get edge-cases-reported current-stats) u1),
          total-complexity-contributed: (+ (get total-complexity-contributed current-stats) severity)
        })
      )
    )
    
    (var-set next-edge-case-id (+ edge-case-id u1))
    (var-set total-edge-cases (+ (var-get total-edge-cases) u1))
    
    (ok edge-case-id)
  )
)

;; Mark an edge case as resolved
(define-public (resolve-edge-case (edge-case-id uint))
  (let
    (
      (edge-case (unwrap! (map-get? edge-cases { edge-case-id: edge-case-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get reporter edge-case)) err-unauthorized)
    (asserts! (not (get resolved edge-case)) err-already-exists)
    
    (map-set edge-cases
      { edge-case-id: edge-case-id }
      (merge edge-case { resolved: true })
    )
    
    (ok true)
  )
)

;; Complete a ticket
(define-public (complete-ticket (ticket-id uint))
  (let
    (
      (ticket (unwrap! (map-get? tickets { ticket-id: ticket-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator ticket)) err-unauthorized)
    (asserts! (not (is-eq (get status ticket) "completed")) err-already-exists)
    
    (map-set tickets
      { ticket-id: ticket-id }
      (merge ticket {
        status: "completed",
        completed-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Record a complexity trigger
(define-public (record-complexity-trigger
  (trigger-name (string-ascii 50))
  (multiplier uint)
  (ticket-id uint))
  (begin
    (asserts! (is-some (map-get? tickets { ticket-id: ticket-id })) err-not-found)
    
    (let
      (
        (current-trigger (default-to
          { trigger-count: u0,
            average-multiplier: u100,
            total-tickets-affected: u0 }
          (map-get? complexity-triggers { trigger-name: trigger-name })))
      )
      (map-set complexity-triggers
        { trigger-name: trigger-name }
        {
          trigger-count: (+ (get trigger-count current-trigger) u1),
          average-multiplier: (/ (+ (* (get average-multiplier current-trigger) (get trigger-count current-trigger)) multiplier)
                                (+ (get trigger-count current-trigger) u1)),
          total-tickets-affected: (+ (get total-tickets-affected current-trigger) u1)
        }
      )
    )
    
    (ok true)
  )
)

;; title: edge-case-discovery-cascade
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



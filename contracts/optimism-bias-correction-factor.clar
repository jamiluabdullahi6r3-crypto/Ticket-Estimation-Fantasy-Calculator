;; Optimism Bias Correction Factor Contract
;; This contract tracks estimation accuracy and calculates bias correction factors
;; to convert optimistic developer estimates into realistic timelines.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-zero-division (err u104))

;; Minimum estimates required to calculate a reliable bias factor
(define-constant min-estimates-for-factor u5)

;; Data Variables
(define-data-var next-estimate-id uint u1)
(define-data-var total-estimates uint u0)
(define-data-var global-bias-factor uint u100) ;; Stored as percentage (100 = 1.0x, 200 = 2.0x)

;; Data Maps
;; Stores individual estimation records
(define-map estimates
  { estimate-id: uint }
  {
    developer: principal,
    ticket-id: uint,
    estimated-hours: uint,
    actual-hours: uint,
    bias-ratio: uint,
    timestamp: uint
  }
)

;; Stores developer-specific statistics
(define-map developer-stats
  { developer: principal }
  {
    total-estimates: uint,
    total-estimated-hours: uint,
    total-actual-hours: uint,
    bias-factor: uint,
    accuracy-score: uint,
    last-updated: uint
  }
)

;; Stores ticket-specific estimation history
(define-map ticket-estimates
  { ticket-id: uint }
  {
    initial-estimate: uint,
    final-actual: uint,
    estimate-count: uint,
    completed: bool
  }
)

;; Stores achievement milestones
(define-map developer-achievements
  { developer: principal }
  {
    accurate-estimates: uint,
    total-tickets: uint,
    best-accuracy: uint,
    worst-accuracy: uint
  }
)

;; Private Functions

;; Calculate bias ratio between estimated and actual hours
;; Returns ratio as percentage (e.g., 200 means actual was 2x estimated)
(define-private (calculate-bias-ratio (estimated uint) (actual uint))
  (if (is-eq estimated u0)
    u0
    (/ (* actual u100) estimated)
  )
)

;; Calculate accuracy score (100 = perfect, lower = less accurate)
(define-private (calculate-accuracy-score (estimated uint) (actual uint))
  (let
    (
      (difference (if (> actual estimated)
                    (- actual estimated)
                    (- estimated actual)))
      (max-value (if (> actual estimated) actual estimated))
    )
    (if (is-eq max-value u0)
      u100
      (- u100 (/ (* difference u100) max-value))
    )
  )
)

;; Update global bias factor based on all estimates
(define-private (update-global-bias-factor)
  (let
    (
      (total (var-get total-estimates))
    )
    (if (>= total min-estimates-for-factor)
      (var-set global-bias-factor (var-get global-bias-factor))
      true
    )
  )
)

;; Read-Only Functions

;; Get estimate details by ID
(define-read-only (get-estimate (estimate-id uint))
  (map-get? estimates { estimate-id: estimate-id })
)

;; Get developer statistics
(define-read-only (get-developer-stats (developer principal))
  (map-get? developer-stats { developer: developer })
)

;; Get developer bias factor
(define-read-only (get-developer-bias-factor (developer principal))
  (match (map-get? developer-stats { developer: developer })
    stats (ok (get bias-factor stats))
    (ok u100) ;; Default 1.0x if no history
  )
)

;; Get ticket estimation history
(define-read-only (get-ticket-info (ticket-id uint))
  (map-get? ticket-estimates { ticket-id: ticket-id })
)

;; Get global bias factor
(define-read-only (get-global-bias-factor)
  (ok (var-get global-bias-factor))
)

;; Apply bias factor to a new estimate
(define-read-only (apply-bias-correction (developer principal) (estimated-hours uint))
  (match (map-get? developer-stats { developer: developer })
    stats
      (ok (/ (* estimated-hours (get bias-factor stats)) u100))
    (ok (/ (* estimated-hours (var-get global-bias-factor)) u100))
  )
)

;; Get developer achievements
(define-read-only (get-achievements (developer principal))
  (map-get? developer-achievements { developer: developer })
)

;; Calculate estimated completion time with bias correction
(define-read-only (get-realistic-estimate (developer principal) (estimated-hours uint))
  (let
    (
      (bias-factor (unwrap! (get-developer-bias-factor developer) (ok u0)))
      (corrected-hours (/ (* estimated-hours bias-factor) u100))
    )
    (ok corrected-hours)
  )
)

;; Public Functions

;; Submit a new estimation record
(define-public (submit-estimate (ticket-id uint) (estimated-hours uint) (actual-hours uint))
  (let
    (
      (estimate-id (var-get next-estimate-id))
      (developer tx-sender)
      (bias-ratio (calculate-bias-ratio estimated-hours actual-hours))
      (accuracy (calculate-accuracy-score estimated-hours actual-hours))
      (current-stats (default-to
        { total-estimates: u0,
          total-estimated-hours: u0,
          total-actual-hours: u0,
          bias-factor: u100,
          accuracy-score: u100,
          last-updated: stacks-block-height }
        (map-get? developer-stats { developer: developer })))
    )
    ;; Validate inputs
    (asserts! (> estimated-hours u0) err-invalid-input)
    (asserts! (> actual-hours u0) err-invalid-input)
    
    ;; Store the estimate record
    (map-set estimates
      { estimate-id: estimate-id }
      {
        developer: developer,
        ticket-id: ticket-id,
        estimated-hours: estimated-hours,
        actual-hours: actual-hours,
        bias-ratio: bias-ratio,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update developer stats
    (let
      (
        (new-total-estimates (+ (get total-estimates current-stats) u1))
        (new-total-estimated (+ (get total-estimated-hours current-stats) estimated-hours))
        (new-total-actual (+ (get total-actual-hours current-stats) actual-hours))
        (new-bias-factor (if (> new-total-estimated u0)
                          (/ (* new-total-actual u100) new-total-estimated)
                          u100))
      )
      (map-set developer-stats
        { developer: developer }
        {
          total-estimates: new-total-estimates,
          total-estimated-hours: new-total-estimated,
          total-actual-hours: new-total-actual,
          bias-factor: new-bias-factor,
          accuracy-score: accuracy,
          last-updated: stacks-block-height
        }
      )
    )
    
    ;; Update ticket info
    (map-set ticket-estimates
      { ticket-id: ticket-id }
      {
        initial-estimate: estimated-hours,
        final-actual: actual-hours,
        estimate-count: u1,
        completed: true
      }
    )
    
    ;; Update achievements
    (let
      (
        (current-achievements (default-to
          { accurate-estimates: u0,
            total-tickets: u0,
            best-accuracy: u0,
            worst-accuracy: u100 }
          (map-get? developer-achievements { developer: developer })))
        (is-accurate (>= accuracy u80))
      )
      (map-set developer-achievements
        { developer: developer }
        {
          accurate-estimates: (if is-accurate
                                (+ (get accurate-estimates current-achievements) u1)
                                (get accurate-estimates current-achievements)),
          total-tickets: (+ (get total-tickets current-achievements) u1),
          best-accuracy: (if (> accuracy (get best-accuracy current-achievements))
                           accuracy
                           (get best-accuracy current-achievements)),
          worst-accuracy: (if (< accuracy (get worst-accuracy current-achievements))
                            accuracy
                            (get worst-accuracy current-achievements))
        }
      )
    )
    
    ;; Increment counters
    (var-set next-estimate-id (+ estimate-id u1))
    (var-set total-estimates (+ (var-get total-estimates) u1))
    (update-global-bias-factor)
    
    (ok estimate-id)
  )
)

;; Initialize a ticket with an estimate (before completion)
(define-public (initialize-ticket (ticket-id uint) (estimated-hours uint))
  (begin
    (asserts! (> estimated-hours u0) err-invalid-input)
    (asserts! (is-none (map-get? ticket-estimates { ticket-id: ticket-id })) err-already-exists)
    
    (map-set ticket-estimates
      { ticket-id: ticket-id }
      {
        initial-estimate: estimated-hours,
        final-actual: u0,
        estimate-count: u1,
        completed: false
      }
    )
    (ok true)
  )
)

;; Complete a ticket and record actual time
(define-public (complete-ticket (ticket-id uint) (actual-hours uint))
  (let
    (
      (ticket-info (unwrap! (map-get? ticket-estimates { ticket-id: ticket-id }) err-not-found))
    )
    (asserts! (> actual-hours u0) err-invalid-input)
    (asserts! (not (get completed ticket-info)) err-already-exists)
    
    ;; Update ticket as completed
    (map-set ticket-estimates
      { ticket-id: ticket-id }
      (merge ticket-info { final-actual: actual-hours, completed: true })
    )
    
    ;; Submit the estimate record
    (submit-estimate ticket-id (get initial-estimate ticket-info) actual-hours)
  )
)

;; Admin function to update global bias factor
(define-public (set-global-bias-factor (new-factor uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-factor u0) err-invalid-input)
    (var-set global-bias-factor new-factor)
    (ok true)
  )
)

;; title: optimism-bias-correction-factor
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




;; title: claims-processor
;; version: 1.0.0
;; summary: Agricultural Insurance Claims Processing Contract
;; description: Handles weather-based claim submissions, validation, and payouts

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-CLAIM-NOT-FOUND (err u201))
(define-constant ERR-CLAIM-ALREADY-EXISTS (err u202))
(define-constant ERR-POLICY-NOT-FOUND (err u203))
(define-constant ERR-POLICY-NOT-ACTIVE (err u204))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u205))
(define-constant ERR-INSUFFICIENT-FUNDS (err u206))
(define-constant ERR-INVALID-WEATHER-DATA (err u207))
(define-constant ERR-CLAIM-PERIOD-EXPIRED (err u208))
(define-constant ERR-INVALID-LOSS-PERCENTAGE (err u209))
(define-constant ERR-WEATHER-THRESHOLD-NOT-MET (err u210))

;; Weather event type constants
(define-constant WEATHER-DROUGHT u1)
(define-constant WEATHER-FLOOD u2)
(define-constant WEATHER-HAIL u3)
(define-constant WEATHER-FROST u4)
(define-constant WEATHER-HURRICANE u5)

;; Claim status constants
(define-constant CLAIM-PENDING u1)
(define-constant CLAIM-APPROVED u2)
(define-constant CLAIM-REJECTED u3)
(define-constant CLAIM-PAID u4)

;; Weather thresholds (for automatic processing)
(define-constant DROUGHT-THRESHOLD u30) ;; 30+ consecutive days without rain
(define-constant FLOOD-THRESHOLD u5) ;; 5+ inches in 24 hours
(define-constant HAIL-THRESHOLD u1) ;; 1+ inch diameter
(define-constant FROST-THRESHOLD u32) ;; Below 32F during growing season
(define-constant HURRICANE-THRESHOLD u74) ;; Category 1+ (74+ mph winds)

;; data vars
(define-data-var next-claim-id uint u1)
(define-data-var total-claims-processed uint u0)
(define-data-var total-payouts uint u0)
(define-data-var oracle-address principal tx-sender)
(define-data-var max-payout-percentage uint u8000) ;; 80% max payout

;; data maps
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    farmer-id: principal,
    weather-event-type: uint,
    loss-percentage: uint, ;; claimed loss percentage (0-10000 basis points)
    payout-amount: uint,
    claim-status: uint,
    submitted-at: uint,
    processed-at: uint,
    weather-data-hash: (buff 32),
    evidence-hash: (buff 32)
  }
)

(define-map weather-events
  { event-id: uint }
  {
    weather-type: uint,
    region-id: uint,
    severity: uint, ;; 1-100 scale
    duration: uint, ;; in hours or days depending on event type
    reported-at: uint,
    verified: bool,
    reporter: principal
  }
)

(define-map policy-claims
  { policy-id: uint }
  { claim-ids: (list 10 uint) }
)

(define-map weather-thresholds
  { weather-type: uint, crop-type: uint }
  { 
    min-loss-threshold: uint, ;; minimum weather severity to trigger claim
    max-payout-percentage: uint ;; max percentage of coverage that can be paid
  }
)

;; public functions

;; Initialize weather thresholds for different crop-weather combinations
(define-public (initialize-weather-thresholds)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    ;; Corn thresholds
    (map-set weather-thresholds { weather-type: WEATHER-DROUGHT, crop-type: u1 } { min-loss-threshold: u20, max-payout-percentage: u8000 })
    (map-set weather-thresholds { weather-type: WEATHER-FLOOD, crop-type: u1 } { min-loss-threshold: u15, max-payout-percentage: u7000 })
    (map-set weather-thresholds { weather-type: WEATHER-HAIL, crop-type: u1 } { min-loss-threshold: u25, max-payout-percentage: u9000 })
    ;; Wheat thresholds
    (map-set weather-thresholds { weather-type: WEATHER-DROUGHT, crop-type: u2 } { min-loss-threshold: u25, max-payout-percentage: u8500 })
    (map-set weather-thresholds { weather-type: WEATHER-FROST, crop-type: u2 } { min-loss-threshold: u30, max-payout-percentage: u9000 })
    ;; Soybeans thresholds
    (map-set weather-thresholds { weather-type: WEATHER-FLOOD, crop-type: u3 } { min-loss-threshold: u20, max-payout-percentage: u7500 })
    (map-set weather-thresholds { weather-type: WEATHER-DROUGHT, crop-type: u3 } { min-loss-threshold: u18, max-payout-percentage: u8000 })
    (ok true)
  )
)

;; Submit a new claim
(define-public (submit-claim
    (policy-id uint)
    (weather-event-type uint)
    (loss-percentage uint)
    (weather-data-hash (buff 32))
    (evidence-hash (buff 32))
  )
  (let
    (
      (claim-id (var-get next-claim-id))
      ;; In a production system, we would validate policy exists via cross-contract call
      ;; For now, we assume the policy-id is valid
    )
    (asserts! (> loss-percentage u0) ERR-INVALID-LOSS-PERCENTAGE)
    (asserts! (<= loss-percentage u10000) ERR-INVALID-LOSS-PERCENTAGE)
    ;; Basic validation - in production would check against policy contract
    (asserts! (> policy-id u0) ERR-POLICY-NOT-FOUND)
      
    ;; Create the claim
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        farmer-id: tx-sender,
        weather-event-type: weather-event-type,
        loss-percentage: loss-percentage,
        payout-amount: u0, ;; To be calculated during processing
        claim-status: CLAIM-PENDING,
        submitted-at: stacks-block-height,
        processed-at: u0,
        weather-data-hash: weather-data-hash,
        evidence-hash: evidence-hash
      }
    )
    
    ;; Add to policy's claim list
    (update-policy-claims policy-id claim-id)
    
    ;; Update counter
    (var-set next-claim-id (+ claim-id u1))
    
    (ok claim-id)
  )
)

;; Process a claim (oracle or admin only)
(define-public (process-claim (claim-id uint) (weather-severity uint) (approve bool))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (var-get oracle-address))) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get claim-status claim) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
    
    (let
      (
        ;; In production, would get policy details from policy contract
        (payout (if approve 
                  (calculate-standalone-payout (get loss-percentage claim) weather-severity)
                  u0))
        (new-status (if approve CLAIM-APPROVED CLAIM-REJECTED))
      )
      ;; Policy validation would happen here in production
      
      ;; Update claim with processing results
      (map-set claims
        { claim-id: claim-id }
        (merge claim {
          payout-amount: payout,
          claim-status: new-status,
          processed-at: stacks-block-height
        })
      )
      
      ;; If approved, execute payout
      (if approve
        (begin
          (try! (execute-payout (get farmer-id claim) payout))
          (var-set total-payouts (+ (var-get total-payouts) payout))
        )
        true
      )
      
      (var-set total-claims-processed (+ (var-get total-claims-processed) u1))
      (ok payout)
    )
  )
)

;; Report weather event (oracle only)
(define-public (report-weather-event
    (weather-type uint)
    (region-id uint)
    (severity uint)
    (duration uint)
  )
  (let
    (
      (event-id (var-get next-claim-id)) ;; Reuse counter for simplicity
    )
    (asserts! (is-eq tx-sender (var-get oracle-address)) ERR-UNAUTHORIZED)
    (asserts! (<= severity u100) ERR-INVALID-WEATHER-DATA)
    
    (map-set weather-events
      { event-id: event-id }
      {
        weather-type: weather-type,
        region-id: region-id,
        severity: severity,
        duration: duration,
        reported-at: stacks-block-height,
        verified: true,
        reporter: tx-sender
      }
    )
    
    (ok event-id)
  )
)

;; Update oracle address (admin only)
(define-public (update-oracle (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set oracle-address new-oracle)
    (ok true)
  )
)

;; read only functions

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

;; Get weather event details
(define-read-only (get-weather-event (event-id uint))
  (map-get? weather-events { event-id: event-id })
)

;; Get policy claims
(define-read-only (get-policy-claims (policy-id uint))
  (default-to { claim-ids: (list) } (map-get? policy-claims { policy-id: policy-id }))
)

;; Calculate potential payout for a claim (standalone version)
(define-read-only (calculate-standalone-payout (loss-percentage uint) (weather-severity uint))
  (let
    (
      ;; Default coverage amount for demonstration
      (coverage-amount u50000) ;; 50,000 microSTX default
      (adjusted-loss (if (< loss-percentage weather-severity) loss-percentage weather-severity))
      (max-payout-pct (var-get max-payout-percentage))
    )
    ;; Payout = coverage * (loss% / 100) * (weather_severity / 100) * max_payout_factor
    (/ (* (* coverage-amount adjusted-loss) max-payout-pct) (* u10000 u10000))
  )
)

;; Check if weather meets threshold for automatic processing
(define-read-only (check-weather-threshold (weather-type uint) (crop-type uint) (severity uint))
  (let
    (
      (threshold-data (map-get? weather-thresholds { weather-type: weather-type, crop-type: crop-type }))
    )
    (if (is-some threshold-data)
      (>= severity (get min-loss-threshold (unwrap-panic threshold-data)))
      false
    )
  )
)

;; Get claims statistics
(define-read-only (get-claims-stats)
  {
    total-claims: (var-get total-claims-processed),
    total-payouts: (var-get total-payouts),
    next-claim-id: (var-get next-claim-id)
  }
)

;; private functions

;; Execute payout to farmer
(define-private (execute-payout (farmer principal) (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INSUFFICIENT-FUNDS)
    (as-contract (stx-transfer? amount tx-sender farmer))
  )
)

;; Update policy's claim list
(define-private (update-policy-claims (policy-id uint) (claim-id uint))
  (let
    (
      (current-claims (default-to { claim-ids: (list) } (map-get? policy-claims { policy-id: policy-id })))
      (updated-list (unwrap-panic (as-max-len? (append (get claim-ids current-claims) claim-id) u10)))
    )
    (map-set policy-claims
      { policy-id: policy-id }
      { claim-ids: updated-list }
    )
    true
  )
)

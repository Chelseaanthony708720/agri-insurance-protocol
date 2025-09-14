
;; title: policy-manager
;; version: 1.0.0
;; summary: Agricultural Insurance Policy Management Contract
;; description: Handles creation, management, and lifecycle of crop insurance policies

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-POLICY-NOT-FOUND (err u101))
(define-constant ERR-POLICY-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-PREMIUM (err u103))
(define-constant ERR-POLICY-EXPIRED (err u104))
(define-constant ERR-POLICY-NOT-ACTIVE (err u105))
(define-constant ERR-INVALID-CROP-TYPE (err u106))
(define-constant ERR-INVALID-COVERAGE-AMOUNT (err u107))
(define-constant ERR-PREMIUM-ALREADY-PAID (err u108))

;; Crop type constants
(define-constant CROP-CORN u1)
(define-constant CROP-WHEAT u2)
(define-constant CROP-SOYBEANS u3)
(define-constant CROP-RICE u4)
(define-constant CROP-COTTON u5)

;; Policy status constants
(define-constant STATUS-PENDING u1)
(define-constant STATUS-ACTIVE u2)
(define-constant STATUS-EXPIRED u3)
(define-constant STATUS-CLAIMED u4)

;; data vars
(define-data-var next-policy-id uint u1)
(define-data-var protocol-fee-rate uint u250) ;; 2.5% in basis points
(define-data-var total-premiums-collected uint u0)
(define-data-var total-policies-created uint u0)

;; data maps
(define-map policies
  { policy-id: uint }
  {
    farmer-id: principal,
    crop-type: uint,
    coverage-area: uint, ;; in acres
    coverage-amount: uint, ;; in microSTX
    premium-amount: uint, ;; in microSTX
    premium-paid: bool,
    status: uint,
    created-at: uint,
    expires-at: uint,
    region-id: uint,
    risk-score: uint
  }
)

(define-map farmer-policies
  { farmer: principal }
  { policy-ids: (list 20 uint) }
)

(define-map crop-risk-multipliers
  { crop-type: uint }
  { multiplier: uint } ;; basis points (10000 = 100%)
)

(define-map region-risk-scores
  { region-id: uint }
  { risk-score: uint } ;; 1-100 scale
)

;; public functions

;; Initialize crop risk multipliers
(define-public (initialize-crop-risks)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set crop-risk-multipliers { crop-type: CROP-CORN } { multiplier: u10000 })
    (map-set crop-risk-multipliers { crop-type: CROP-WHEAT } { multiplier: u11000 })
    (map-set crop-risk-multipliers { crop-type: CROP-SOYBEANS } { multiplier: u9500 })
    (map-set crop-risk-multipliers { crop-type: CROP-RICE } { multiplier: u12000 })
    (map-set crop-risk-multipliers { crop-type: CROP-COTTON } { multiplier: u13000 })
    (ok true)
  )
)

;; Create a new insurance policy
(define-public (create-policy 
    (crop-type uint)
    (coverage-area uint)
    (coverage-amount uint)
    (region-id uint)
    (duration-blocks uint)
  )
  (let
    (
      (policy-id (var-get next-policy-id))
      (premium (calculate-premium crop-type coverage-amount coverage-area region-id duration-blocks))
      (expires-at (+ stacks-block-height duration-blocks))
    )
    (asserts! (is-valid-crop-type crop-type) ERR-INVALID-CROP-TYPE)
    (asserts! (> coverage-amount u0) ERR-INVALID-COVERAGE-AMOUNT)
    (asserts! (> coverage-area u0) ERR-INVALID-COVERAGE-AMOUNT)
    (asserts! (is-none (map-get? policies { policy-id: policy-id })) ERR-POLICY-ALREADY-EXISTS)
    
    ;; Create the policy
    (map-set policies
      { policy-id: policy-id }
      {
        farmer-id: tx-sender,
        crop-type: crop-type,
        coverage-area: coverage-area,
        coverage-amount: coverage-amount,
        premium-amount: premium,
        premium-paid: false,
        status: STATUS-PENDING,
        created-at: stacks-block-height,
        expires-at: expires-at,
        region-id: region-id,
        risk-score: (default-to u50 (get risk-score (map-get? region-risk-scores { region-id: region-id })))
      }
    )
    
    ;; Add to farmer's policy list
    (update-farmer-policies tx-sender policy-id)
    
    ;; Update counters
    (var-set next-policy-id (+ policy-id u1))
    (var-set total-policies-created (+ (var-get total-policies-created) u1))
    
    (ok policy-id)
  )
)

;; Pay premium for a policy
(define-public (pay-premium (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
      (premium-amount (get premium-amount policy))
    )
    (asserts! (is-eq (get farmer-id policy) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get premium-paid policy) false) ERR-PREMIUM-ALREADY-PAID)
    
    ;; Transfer premium payment
    (try! (stx-transfer? premium-amount tx-sender (as-contract tx-sender)))
    
    ;; Update policy status
    (map-set policies
      { policy-id: policy-id }
      (merge policy { premium-paid: true, status: STATUS-ACTIVE })
    )
    
    ;; Update total premiums collected
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium-amount))
    
    (ok true)
  )
)

;; Update region risk scores (admin only)
(define-public (update-region-risk (region-id uint) (risk-score uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= risk-score u100) (err u109))
    (map-set region-risk-scores { region-id: region-id } { risk-score: risk-score })
    (ok true)
  )
)

;; Cancel policy (before premium payment)
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
    )
    (asserts! (is-eq (get farmer-id policy) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get premium-paid policy) false) (err u110))
    
    ;; Update policy status to expired
    (map-set policies
      { policy-id: policy-id }
      (merge policy { status: STATUS-EXPIRED })
    )
    
    (ok true)
  )
)

;; read only functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

;; Get farmer's policies
(define-read-only (get-farmer-policies (farmer principal))
  (default-to { policy-ids: (list) } (map-get? farmer-policies { farmer: farmer }))
)

;; Calculate premium for a policy
(define-read-only (calculate-premium 
    (crop-type uint)
    (coverage-amount uint)
    (coverage-area uint)
    (region-id uint)
    (duration-blocks uint)
  )
  (let
    (
      (base-rate u500) ;; 5% base rate in basis points
      (crop-multiplier (default-to u10000 (get multiplier (map-get? crop-risk-multipliers { crop-type: crop-type }))))
      (region-risk (default-to u50 (get risk-score (map-get? region-risk-scores { region-id: region-id }))))
      (duration-factor (/ duration-blocks u2016)) ;; Roughly 2 weeks in blocks
      (area-factor (+ u5000 (* coverage-area u100))) ;; Area scaling
    )
    ;; Premium = (coverage-amount * base-rate * crop-multiplier * region-risk * duration-factor) / (10000 * 100 * area-factor)
    (/ (* (* (* (* coverage-amount base-rate) crop-multiplier) region-risk) duration-factor)
       (* (* u10000 u100) (if (>= area-factor u5000) area-factor u5000))
    )
  )
)

;; Check if crop type is valid
(define-read-only (is-valid-crop-type (crop-type uint))
  (or
    (is-eq crop-type CROP-CORN)
    (or
      (is-eq crop-type CROP-WHEAT)
      (or
        (is-eq crop-type CROP-SOYBEANS)
        (or
          (is-eq crop-type CROP-RICE)
          (is-eq crop-type CROP-COTTON)
        )
      )
    )
  )
)

;; Get protocol statistics
(define-read-only (get-protocol-stats)
  {
    total-policies: (var-get total-policies-created),
    total-premiums: (var-get total-premiums-collected),
    next-policy-id: (var-get next-policy-id)
  }
)

;; private functions

;; Update farmer's policy list
(define-private (update-farmer-policies (farmer principal) (policy-id uint))
  (let
    (
      (current-policies (default-to { policy-ids: (list) } (map-get? farmer-policies { farmer: farmer })))
      (updated-list (unwrap-panic (as-max-len? (append (get policy-ids current-policies) policy-id) u20)))
    )
    (map-set farmer-policies
      { farmer: farmer }
      { policy-ids: updated-list }
    )
    true
  )
)

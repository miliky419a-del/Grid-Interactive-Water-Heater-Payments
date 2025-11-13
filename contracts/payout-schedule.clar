;; title: payout-schedule
;; version: 1.0.0
;; summary: Monthly capacity + performance payments with clawbacks
;; description: Manages payment distribution, capacity payments, performance incentives, and clawback enforcement

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-enrollment-not-found (err u301))
(define-constant err-already-enrolled (err u302))
(define-constant err-payment-not-found (err u303))
(define-constant err-already-paid (err u304))
(define-constant err-insufficient-balance (err u305))
(define-constant err-invalid-score (err u306))
(define-constant err-clawback-not-found (err u307))
(define-constant err-invalid-amount (err u308))

;; Payment configuration (in microSTX)
(define-constant capacity-payment-base u1000000)      ;; 1 STX base payment
(define-constant performance-multiplier u10)          ;; Multiplier for performance bonus
(define-constant clawback-penalty u500000)            ;; 0.5 STX penalty
(define-constant min-performance-score u7000)         ;; 70% minimum to avoid clawback

;; Payment periods (blocks per month ~ 4320 blocks)
(define-constant blocks-per-month u4320)

;; Data Variables
(define-data-var total-enrolled-devices uint u0)
(define-data-var total-payments-distributed uint u0)
(define-data-var total-amount-distributed uint u0)
(define-data-var total-clawbacks uint u0)
(define-data-var contract-balance uint u0)

;; Data Maps
(define-map device-enrollment
  { device-id: (string-ascii 64) }
  {
    owner: principal,
    capacity: uint,
    enrolled-at: uint,
    active: bool,
    commitment-level: uint
  }
)

(define-map payment-records
  { device-id: (string-ascii 64), period: uint }
  {
    capacity-payment: uint,
    performance-payment: uint,
    total-payment: uint,
    performance-score: uint,
    paid-at: uint,
    recipient: principal,
    processed: bool
  }
)

(define-map clawback-records
  { device-id: (string-ascii 64), period: uint }
  {
    amount: uint,
    reason: (string-ascii 128),
    applied-at: uint,
    processed: bool
  }
)

(define-map device-payment-history
  { device-id: (string-ascii 64) }
  {
    total-payments: uint,
    total-earned: uint,
    total-clawbacks: uint,
    net-earnings: uint,
    last-payment-period: uint
  }
)

(define-map period-summary
  { period: uint }
  {
    total-devices-paid: uint,
    total-amount: uint,
    total-clawbacks: uint,
    processed-at: uint
  }
)

;; Private Functions
(define-private (calculate-capacity-payment (capacity uint) (commitment uint))
  (/ (* capacity-payment-base capacity commitment) u100)
)

(define-private (calculate-performance-payment (performance-score uint) (capacity uint))
  (if (>= performance-score min-performance-score)
    (/ (* performance-score capacity performance-multiplier) u100)
    u0
  )
)

(define-private (should-apply-clawback (performance-score uint))
  (< performance-score min-performance-score)
)

(define-private (get-current-period)
  (/ stacks-block-height blocks-per-month)
)

;; Public Functions
(define-public (enroll-device 
  (device-id (string-ascii 64))
  (owner principal)
  (capacity uint)
  (commitment-level uint))
  (let
    (
      (existing (map-get? device-enrollment { device-id: device-id }))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none existing) err-already-enrolled)
    (map-set device-enrollment
      { device-id: device-id }
      {
        owner: owner,
        capacity: capacity,
        enrolled-at: stacks-block-height,
        active: true,
        commitment-level: commitment-level
      }
    )
    (map-set device-payment-history
      { device-id: device-id }
      {
        total-payments: u0,
        total-earned: u0,
        total-clawbacks: u0,
        net-earnings: u0,
        last-payment-period: u0
      }
    )
    (var-set total-enrolled-devices (+ (var-get total-enrolled-devices) u1))
    (ok true)
  )
)

(define-public (distribute-payment
  (device-id (string-ascii 64))
  (performance-score uint)
  (period uint))
  (let
    (
      (enrollment (unwrap! (map-get? device-enrollment { device-id: device-id }) err-enrollment-not-found))
      (existing-payment (map-get? payment-records { device-id: device-id, period: period }))
      (capacity-pmt (calculate-capacity-payment (get capacity enrollment) (get commitment-level enrollment)))
      (performance-pmt (calculate-performance-payment performance-score (get capacity enrollment)))
      (total-pmt (+ capacity-pmt performance-pmt))
      (history (default-to 
        { total-payments: u0, total-earned: u0, total-clawbacks: u0, net-earnings: u0, last-payment-period: u0 }
        (map-get? device-payment-history { device-id: device-id })
      ))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get active enrollment) err-enrollment-not-found)
    (asserts! (is-none existing-payment) err-already-paid)
    (asserts! (>= (var-get contract-balance) total-pmt) err-insufficient-balance)
    
    ;; Record payment
    (map-set payment-records
      { device-id: device-id, period: period }
      {
        capacity-payment: capacity-pmt,
        performance-payment: performance-pmt,
        total-payment: total-pmt,
        performance-score: performance-score,
        paid-at: stacks-block-height,
        recipient: (get owner enrollment),
        processed: true
      }
    )
    
    ;; Update payment history
    (map-set device-payment-history
      { device-id: device-id }
      {
        total-payments: (+ (get total-payments history) u1),
        total-earned: (+ (get total-earned history) total-pmt),
        total-clawbacks: (get total-clawbacks history),
        net-earnings: (+ (get net-earnings history) total-pmt),
        last-payment-period: period
      }
    )
    
    ;; Update contract stats
    (var-set contract-balance (- (var-get contract-balance) total-pmt))
    (var-set total-payments-distributed (+ (var-get total-payments-distributed) u1))
    (var-set total-amount-distributed (+ (var-get total-amount-distributed) total-pmt))
    
    ;; Apply clawback if performance is below threshold
    (if (should-apply-clawback performance-score)
      (begin
        (unwrap! (apply-clawback device-id period) err-invalid-score)
        (ok total-pmt)
      )
      (ok total-pmt)
    )
  )
)

(define-public (apply-clawback (device-id (string-ascii 64)) (period uint))
  (let
    (
      (enrollment (unwrap! (map-get? device-enrollment { device-id: device-id }) err-enrollment-not-found))
      (existing-clawback (map-get? clawback-records { device-id: device-id, period: period }))
      (history (default-to 
        { total-payments: u0, total-earned: u0, total-clawbacks: u0, net-earnings: u0, last-payment-period: u0 }
        (map-get? device-payment-history { device-id: device-id })
      ))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none existing-clawback) err-clawback-not-found)
    
    ;; Record clawback
    (map-set clawback-records
      { device-id: device-id, period: period }
      {
        amount: clawback-penalty,
        reason: "Performance below minimum threshold",
        applied-at: stacks-block-height,
        processed: true
      }
    )
    
    ;; Update payment history
    (map-set device-payment-history
      { device-id: device-id }
      {
        total-payments: (get total-payments history),
        total-earned: (get total-earned history),
        total-clawbacks: (+ (get total-clawbacks history) clawback-penalty),
        net-earnings: (- (get net-earnings history) clawback-penalty),
        last-payment-period: (get last-payment-period history)
      }
    )
    
    (var-set total-clawbacks (+ (var-get total-clawbacks) u1))
    (ok clawback-penalty)
  )
)

(define-public (fund-contract (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)
  )
)

(define-public (deactivate-enrollment (device-id (string-ascii 64)))
  (let
    (
      (enrollment (unwrap! (map-get? device-enrollment { device-id: device-id }) err-enrollment-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set device-enrollment
      { device-id: device-id }
      (merge enrollment { active: false })
    )
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-enrollment (device-id (string-ascii 64)))
  (ok (unwrap! (map-get? device-enrollment { device-id: device-id }) err-enrollment-not-found))
)

(define-read-only (get-payment-record (device-id (string-ascii 64)) (period uint))
  (ok (unwrap! (map-get? payment-records { device-id: device-id, period: period }) err-payment-not-found))
)

(define-read-only (get-clawback-record (device-id (string-ascii 64)) (period uint))
  (ok (unwrap! (map-get? clawback-records { device-id: device-id, period: period }) err-clawback-not-found))
)

(define-read-only (get-payment-history (device-id (string-ascii 64)))
  (ok (default-to 
    { total-payments: u0, total-earned: u0, total-clawbacks: u0, net-earnings: u0, last-payment-period: u0 }
    (map-get? device-payment-history { device-id: device-id })
  ))
)

(define-read-only (get-contract-balance)
  (ok (var-get contract-balance))
)

(define-read-only (get-total-enrolled-devices)
  (ok (var-get total-enrolled-devices))
)

(define-read-only (get-total-payments-distributed)
  (ok (var-get total-payments-distributed))
)

(define-read-only (get-total-amount-distributed)
  (ok (var-get total-amount-distributed))
)

(define-read-only (get-total-clawbacks)
  (ok (var-get total-clawbacks))
)

(define-read-only (get-current-payment-period)
  (ok (get-current-period))
)


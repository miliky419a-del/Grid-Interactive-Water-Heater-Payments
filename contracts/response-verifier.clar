;; title: response-verifier
;; version: 1.0.0
;; summary: Fast and slow response scoring against grid signals
;; description: Evaluates device performance and calculates compliance scores for grid frequency response

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-signal-not-found (err u201))
(define-constant err-signal-already-exists (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-invalid-response (err u204))
(define-constant err-response-not-found (err u205))
(define-constant err-device-not-found (err u206))
(define-constant err-score-already-exists (err u207))

;; Response types
(define-constant response-type-fast u1)      ;; Sub-second response
(define-constant response-type-slow u2)      ;; Minutes response
(define-constant response-type-capacity u3)  ;; Capacity availability

;; Scoring thresholds (percentage * 100 for precision)
(define-constant excellent-threshold u9500)  ;; 95%
(define-constant good-threshold u8500)       ;; 85%
(define-constant acceptable-threshold u7000) ;; 70%
(define-constant poor-threshold u5000)       ;; 50%

;; Max tolerance (percentage * 100)
(define-constant max-tolerance u2000)        ;; 20% deviation allowed

;; Data Variables
(define-data-var total-signals uint u0)
(define-data-var total-responses uint u0)
(define-data-var total-scores uint u0)

;; Data Maps
(define-map grid-signals
  { signal-id: (string-ascii 64) }
  {
    timestamp: uint,
    expected-response: uint,
    response-type: uint,
    duration: uint,
    issued-by: principal,
    active: bool
  }
)

(define-map device-responses
  { signal-id: (string-ascii 64), device-id: (string-ascii 64) }
  {
    actual-response: uint,
    response-time: uint,
    timestamp: uint,
    submitted-by: principal,
    verified: bool
  }
)

(define-map performance-scores
  { signal-id: (string-ascii 64), device-id: (string-ascii 64) }
  {
    score: uint,
    accuracy: uint,
    speed-score: uint,
    calculated-at: uint,
    quality-rating: uint
  }
)

(define-map device-aggregate-scores
  { device-id: (string-ascii 64) }
  {
    total-responses: uint,
    total-score: uint,
    average-score: uint,
    excellent-count: uint,
    good-count: uint,
    acceptable-count: uint,
    poor-count: uint
  }
)

;; Private Functions
(define-private (calculate-accuracy (expected uint) (actual uint))
  (let
    (
      (diff (if (> expected actual) (- expected actual) (- actual expected)))
      (percent-diff (/ (* diff u10000) expected))
    )
    (if (<= percent-diff max-tolerance)
      (- u10000 percent-diff)
      u0
    )
  )
)

(define-private (calculate-speed-score (response-time uint) (duration uint))
  (if (<= response-time duration)
    u10000
    (/ (* duration u10000) response-time)
  )
)

(define-private (calculate-overall-score (accuracy uint) (speed-score uint))
  (/ (+ (* accuracy u60) (* speed-score u40)) u100)
)

(define-private (get-quality-rating (score uint))
  (if (>= score excellent-threshold)
    u4
    (if (>= score good-threshold)
      u3
      (if (>= score acceptable-threshold)
        u2
        (if (>= score poor-threshold)
          u1
          u0
        )
      )
    )
  )
)

;; Public Functions
(define-public (issue-grid-signal 
  (signal-id (string-ascii 64))
  (expected-response uint)
  (response-type uint)
  (duration uint))
  (let
    (
      (existing-signal (map-get? grid-signals { signal-id: signal-id }))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none existing-signal) err-signal-already-exists)
    (map-set grid-signals
      { signal-id: signal-id }
      {
        timestamp: stacks-block-height,
        expected-response: expected-response,
        response-type: response-type,
        duration: duration,
        issued-by: tx-sender,
        active: true
      }
    )
    (var-set total-signals (+ (var-get total-signals) u1))
    (ok true)
  )
)

(define-public (submit-response
  (signal-id (string-ascii 64))
  (device-id (string-ascii 64))
  (actual-response uint)
  (response-time uint))
  (let
    (
      (signal (unwrap! (map-get? grid-signals { signal-id: signal-id }) err-signal-not-found))
      (existing-response (map-get? device-responses { signal-id: signal-id, device-id: device-id }))
    )
    (asserts! (get active signal) err-signal-not-found)
    (asserts! (is-none existing-response) err-response-not-found)
    (map-set device-responses
      { signal-id: signal-id, device-id: device-id }
      {
        actual-response: actual-response,
        response-time: response-time,
        timestamp: stacks-block-height,
        submitted-by: tx-sender,
        verified: false
      }
    )
    (var-set total-responses (+ (var-get total-responses) u1))
    (ok true)
  )
)

(define-public (verify-and-score
  (signal-id (string-ascii 64))
  (device-id (string-ascii 64)))
  (let
    (
      (signal (unwrap! (map-get? grid-signals { signal-id: signal-id }) err-signal-not-found))
      (response (unwrap! (map-get? device-responses { signal-id: signal-id, device-id: device-id }) err-response-not-found))
      (accuracy (calculate-accuracy (get expected-response signal) (get actual-response response)))
      (speed-score (calculate-speed-score (get response-time response) (get duration signal)))
      (overall-score (calculate-overall-score accuracy speed-score))
      (quality (get-quality-rating overall-score))
      (aggregate (default-to 
        { total-responses: u0, total-score: u0, average-score: u0, excellent-count: u0, good-count: u0, acceptable-count: u0, poor-count: u0 }
        (map-get? device-aggregate-scores { device-id: device-id })
      ))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get verified response)) err-score-already-exists)
    
    ;; Save performance score
    (map-set performance-scores
      { signal-id: signal-id, device-id: device-id }
      {
        score: overall-score,
        accuracy: accuracy,
        speed-score: speed-score,
        calculated-at: stacks-block-height,
        quality-rating: quality
      }
    )
    
    ;; Mark response as verified
    (map-set device-responses
      { signal-id: signal-id, device-id: device-id }
      (merge response { verified: true })
    )
    
    ;; Update aggregate scores
    (map-set device-aggregate-scores
      { device-id: device-id }
      {
        total-responses: (+ (get total-responses aggregate) u1),
        total-score: (+ (get total-score aggregate) overall-score),
        average-score: (/ (+ (get total-score aggregate) overall-score) (+ (get total-responses aggregate) u1)),
        excellent-count: (+ (get excellent-count aggregate) (if (is-eq quality u4) u1 u0)),
        good-count: (+ (get good-count aggregate) (if (is-eq quality u3) u1 u0)),
        acceptable-count: (+ (get acceptable-count aggregate) (if (is-eq quality u2) u1 u0)),
        poor-count: (+ (get poor-count aggregate) (if (is-eq quality u1) u1 u0))
      }
    )
    
    (var-set total-scores (+ (var-get total-scores) u1))
    (ok overall-score)
  )
)

(define-public (close-signal (signal-id (string-ascii 64)))
  (let
    (
      (signal (unwrap! (map-get? grid-signals { signal-id: signal-id }) err-signal-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set grid-signals
      { signal-id: signal-id }
      (merge signal { active: false })
    )
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-grid-signal (signal-id (string-ascii 64)))
  (ok (unwrap! (map-get? grid-signals { signal-id: signal-id }) err-signal-not-found))
)

(define-read-only (get-device-response (signal-id (string-ascii 64)) (device-id (string-ascii 64)))
  (ok (unwrap! (map-get? device-responses { signal-id: signal-id, device-id: device-id }) err-response-not-found))
)

(define-read-only (get-performance-score (signal-id (string-ascii 64)) (device-id (string-ascii 64)))
  (ok (unwrap! (map-get? performance-scores { signal-id: signal-id, device-id: device-id }) err-response-not-found))
)

(define-read-only (get-device-aggregate-score (device-id (string-ascii 64)))
  (ok (default-to 
    { total-responses: u0, total-score: u0, average-score: u0, excellent-count: u0, good-count: u0, acceptable-count: u0, poor-count: u0 }
    (map-get? device-aggregate-scores { device-id: device-id })
  ))
)

(define-read-only (get-total-signals)
  (ok (var-get total-signals))
)

(define-read-only (get-total-responses)
  (ok (var-get total-responses))
)

(define-read-only (get-total-scores)
  (ok (var-get total-scores))
)


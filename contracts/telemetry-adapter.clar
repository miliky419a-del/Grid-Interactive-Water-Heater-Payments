;; title: telemetry-adapter
;; version: 1.0.0
;; summary: CTA-2045/OCF gateway for real-time setpoint and state telemetry
;; description: Manages device registration and telemetry submission for grid-interactive water heaters

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-device-not-found (err u101))
(define-constant err-device-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-temperature (err u104))
(define-constant err-invalid-setpoint (err u105))
(define-constant err-invalid-state (err u106))
(define-constant err-device-inactive (err u107))

;; Device states
(define-constant state-idle u0)
(define-constant state-heating u1)
(define-constant state-standby u2)
(define-constant state-responding u3)

;; Temperature limits (in Celsius * 10 for precision)
(define-constant min-temperature u200)  ;; 20.0C
(define-constant max-temperature u800)  ;; 80.0C
(define-constant min-setpoint u300)     ;; 30.0C
(define-constant max-setpoint u700)     ;; 70.0C

;; Data Variables
(define-data-var total-devices uint u0)
(define-data-var total-telemetry-records uint u0)

;; Data Maps
(define-map devices
  { device-id: (string-ascii 64) }
  {
    owner: principal,
    capacity: uint,
    registered-at: uint,
    active: bool,
    last-telemetry: uint
  }
)

(define-map telemetry-records
  { device-id: (string-ascii 64), record-id: uint }
  {
    timestamp: uint,
    temperature: uint,
    setpoint: uint,
    state: uint,
    energy-consumed: uint,
    submitted-by: principal
  }
)

(define-map device-record-count
  { device-id: (string-ascii 64) }
  { count: uint }
)

(define-map owner-devices
  { owner: principal, device-id: (string-ascii 64) }
  { exists: bool }
)

;; Private Functions
(define-private (is-valid-temperature (temp uint))
  (and (>= temp min-temperature) (<= temp max-temperature))
)

(define-private (is-valid-setpoint (setpoint uint))
  (and (>= setpoint min-setpoint) (<= setpoint max-setpoint))
)

(define-private (is-valid-state (state uint))
  (or (is-eq state state-idle)
      (is-eq state state-heating)
      (is-eq state state-standby)
      (is-eq state state-responding))
)

;; Public Functions
(define-public (register-device (device-id (string-ascii 64)) (capacity uint) (owner principal))
  (let
    (
      (existing-device (map-get? devices { device-id: device-id }))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none existing-device) err-device-already-exists)
    (map-set devices
      { device-id: device-id }
      {
        owner: owner,
        capacity: capacity,
        registered-at: stacks-block-height,
        active: true,
        last-telemetry: u0
      }
    )
    (map-set owner-devices
      { owner: owner, device-id: device-id }
      { exists: true }
    )
    (map-set device-record-count
      { device-id: device-id }
      { count: u0 }
    )
    (var-set total-devices (+ (var-get total-devices) u1))
    (ok true)
  )
)

(define-public (submit-telemetry 
  (device-id (string-ascii 64))
  (temperature uint)
  (setpoint uint)
  (state uint)
  (energy-consumed uint))
  (let
    (
      (device (unwrap! (map-get? devices { device-id: device-id }) err-device-not-found))
      (record-count (default-to { count: u0 } (map-get? device-record-count { device-id: device-id })))
      (new-record-id (get count record-count))
    )
    (asserts! (is-eq tx-sender (get owner device)) err-unauthorized)
    (asserts! (get active device) err-device-inactive)
    (asserts! (is-valid-temperature temperature) err-invalid-temperature)
    (asserts! (is-valid-setpoint setpoint) err-invalid-setpoint)
    (asserts! (is-valid-state state) err-invalid-state)
    
    (map-set telemetry-records
      { device-id: device-id, record-id: new-record-id }
      {
        timestamp: stacks-block-height,
        temperature: temperature,
        setpoint: setpoint,
        state: state,
        energy-consumed: energy-consumed,
        submitted-by: tx-sender
      }
    )
    
    (map-set device-record-count
      { device-id: device-id }
      { count: (+ new-record-id u1) }
    )
    
    (map-set devices
      { device-id: device-id }
      (merge device { last-telemetry: stacks-block-height })
    )
    
    (var-set total-telemetry-records (+ (var-get total-telemetry-records) u1))
    (ok new-record-id)
  )
)

(define-public (deactivate-device (device-id (string-ascii 64)))
  (let
    (
      (device (unwrap! (map-get? devices { device-id: device-id }) err-device-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set devices
      { device-id: device-id }
      (merge device { active: false })
    )
    (ok true)
  )
)

(define-public (activate-device (device-id (string-ascii 64)))
  (let
    (
      (device (unwrap! (map-get? devices { device-id: device-id }) err-device-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set devices
      { device-id: device-id }
      (merge device { active: true })
    )
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-device (device-id (string-ascii 64)))
  (ok (unwrap! (map-get? devices { device-id: device-id }) err-device-not-found))
)

(define-read-only (get-telemetry (device-id (string-ascii 64)) (record-id uint))
  (ok (unwrap! (map-get? telemetry-records { device-id: device-id, record-id: record-id }) err-device-not-found))
)

(define-read-only (get-device-record-count (device-id (string-ascii 64)))
  (ok (default-to { count: u0 } (map-get? device-record-count { device-id: device-id })))
)

(define-read-only (get-total-devices)
  (ok (var-get total-devices))
)

(define-read-only (get-total-telemetry-records)
  (ok (var-get total-telemetry-records))
)

(define-read-only (is-device-active (device-id (string-ascii 64)))
  (match (map-get? devices { device-id: device-id })
    device (ok (get active device))
    err-device-not-found
  )
)

(define-read-only (get-last-telemetry-block (device-id (string-ascii 64)))
  (match (map-get? devices { device-id: device-id })
    device (ok (get last-telemetry device))
    err-device-not-found
  )
)


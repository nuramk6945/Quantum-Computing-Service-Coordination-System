;; Quantum Processors Contract
;; Manages quantum processor registration, specifications, and availability

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROCESSOR-NOT-FOUND (err u101))
(define-constant ERR-PROCESSOR-EXISTS (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-PROCESSOR-OFFLINE (err u104))

;; Data Variables
(define-data-var next-processor-id uint u1)

;; Data Maps
(define-map processors
  { processor-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    qubits: uint,
    coherence-time: uint,
    gate-fidelity: uint,
    status: (string-ascii 16),
    hourly-rate: uint,
    created-at: uint
  }
)

(define-map processor-usage
  { processor-id: uint }
  {
    total-jobs: uint,
    total-runtime: uint,
    last-used: uint,
    maintenance-due: uint
  }
)

(define-map processor-access
  { processor-id: uint, user: principal }
  { access-level: (string-ascii 16), granted-at: uint }
)

;; Public Functions

;; Register a new quantum processor
(define-public (register-processor (name (string-ascii 64)) (qubits uint) (coherence-time uint) (gate-fidelity uint) (hourly-rate uint))
  (let ((processor-id (var-get next-processor-id)))
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> qubits u0) ERR-INVALID-INPUT)
    (asserts! (> coherence-time u0) ERR-INVALID-INPUT)
    (asserts! (<= gate-fidelity u100) ERR-INVALID-INPUT)
    (asserts! (> hourly-rate u0) ERR-INVALID-INPUT)

    (map-set processors
      { processor-id: processor-id }
      {
        owner: tx-sender,
        name: name,
        qubits: qubits,
        coherence-time: coherence-time,
        gate-fidelity: gate-fidelity,
        status: "online",
        hourly-rate: hourly-rate,
        created-at: block-height
      }
    )

    (map-set processor-usage
      { processor-id: processor-id }
      {
        total-jobs: u0,
        total-runtime: u0,
        last-used: u0,
        maintenance-due: (+ block-height u1000)
      }
    )

    (var-set next-processor-id (+ processor-id u1))
    (ok processor-id)
  )
)

;; Update processor status
(define-public (update-processor-status (processor-id uint) (new-status (string-ascii 16)))
  (let ((processor (unwrap! (map-get? processors { processor-id: processor-id }) ERR-PROCESSOR-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get owner processor)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq new-status "online") (is-eq new-status "offline") (is-eq new-status "maintenance")) ERR-INVALID-INPUT)

    (map-set processors
      { processor-id: processor-id }
      (merge processor { status: new-status })
    )
    (ok true)
  )
)

;; Grant access to a processor
(define-public (grant-access (processor-id uint) (user principal) (access-level (string-ascii 16)))
  (let ((processor (unwrap! (map-get? processors { processor-id: processor-id }) ERR-PROCESSOR-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get owner processor)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq access-level "read") (is-eq access-level "execute") (is-eq access-level "admin")) ERR-INVALID-INPUT)

    (map-set processor-access
      { processor-id: processor-id, user: user }
      { access-level: access-level, granted-at: block-height }
    )
    (ok true)
  )
)

;; Update processor usage statistics
(define-public (update-usage-stats (processor-id uint) (runtime uint))
  (let (
    (processor (unwrap! (map-get? processors { processor-id: processor-id }) ERR-PROCESSOR-NOT-FOUND))
    (usage (unwrap! (map-get? processor-usage { processor-id: processor-id }) ERR-PROCESSOR-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get owner processor)) ERR-NOT-AUTHORIZED)
    (asserts! (> runtime u0) ERR-INVALID-INPUT)

    (map-set processor-usage
      { processor-id: processor-id }
      {
        total-jobs: (+ (get total-jobs usage) u1),
        total-runtime: (+ (get total-runtime usage) runtime),
        last-used: block-height,
        maintenance-due: (get maintenance-due usage)
      }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get processor details
(define-read-only (get-processor (processor-id uint))
  (map-get? processors { processor-id: processor-id })
)

;; Get processor usage statistics
(define-read-only (get-processor-usage (processor-id uint))
  (map-get? processor-usage { processor-id: processor-id })
)

;; Check if user has access to processor
(define-read-only (has-access (processor-id uint) (user principal))
  (match (map-get? processor-access { processor-id: processor-id, user: user })
    access-info true
    false
  )
)

;; Get user's access level for processor
(define-read-only (get-access-level (processor-id uint) (user principal))
  (map-get? processor-access { processor-id: processor-id, user: user })
)

;; Check if processor is available for jobs
(define-read-only (is-processor-available (processor-id uint))
  (match (map-get? processors { processor-id: processor-id })
    processor (is-eq (get status processor) "online")
    false
  )
)

;; Get total number of processors
(define-read-only (get-total-processors)
  (- (var-get next-processor-id) u1)
)

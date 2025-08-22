;; Job Scheduler Contract
;; Manages quantum computing job submission, queuing, and execution

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-JOB-NOT-FOUND (err u201))
(define-constant ERR-INVALID-INPUT (err u202))
(define-constant ERR-PROCESSOR-UNAVAILABLE (err u203))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u204))
(define-constant ERR-JOB-ALREADY-RUNNING (err u205))

;; Data Variables
(define-data-var next-job-id uint u1)
(define-data-var queue-size uint u0)

;; Data Maps
(define-map jobs
  { job-id: uint }
  {
    submitter: principal,
    processor-id: uint,
    circuit-hash: (buff 32),
    priority: uint,
    estimated-duration: uint,
    status: (string-ascii 16),
    submitted-at: uint,
    started-at: uint,
    completed-at: uint,
    result-hash: (optional (buff 32))
  }
)

(define-map job-queue
  { position: uint }
  { job-id: uint, priority: uint }
)

(define-map job-payments
  { job-id: uint }
  {
    amount: uint,
    paid: bool,
    refunded: bool,
    payment-block: uint
  }
)

(define-map processor-schedule
  { processor-id: uint, time-slot: uint }
  { job-id: uint, duration: uint }
)

;; Public Functions

;; Submit a new quantum computing job
(define-public (submit-job (processor-id uint) (circuit-hash (buff 32)) (priority uint) (estimated-duration uint))
  (let (
    (job-id (var-get next-job-id))
    (current-queue-size (var-get queue-size))
  )
    (asserts! (> priority u0) ERR-INVALID-INPUT)
    (asserts! (<= priority u10) ERR-INVALID-INPUT)
    (asserts! (> estimated-duration u0) ERR-INVALID-INPUT)
    (asserts! (> (len circuit-hash) u0) ERR-INVALID-INPUT)

    ;; Create job record
    (map-set jobs
      { job-id: job-id }
      {
        submitter: tx-sender,
        processor-id: processor-id,
        circuit-hash: circuit-hash,
        priority: priority,
        estimated-duration: estimated-duration,
        status: "queued",
        submitted-at: block-height,
        started-at: u0,
        completed-at: u0,
        result-hash: none
      }
    )

    ;; Add to queue
    (map-set job-queue
      { position: current-queue-size }
      { job-id: job-id, priority: priority }
    )

    (var-set next-job-id (+ job-id u1))
    (var-set queue-size (+ current-queue-size u1))
    (ok job-id)
  )
)

;; Start job execution
(define-public (start-job (job-id uint))
  (let ((job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND)))
    (asserts! (is-eq (get status job) "queued") ERR-JOB-ALREADY-RUNNING)

    (map-set jobs
      { job-id: job-id }
      (merge job {
        status: "running",
        started-at: block-height
      })
    )
    (ok true)
  )
)

;; Complete job execution
(define-public (complete-job (job-id uint) (result-hash (buff 32)))
  (let ((job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND)))
    (asserts! (is-eq (get status job) "running") ERR-INVALID-INPUT)

    (map-set jobs
      { job-id: job-id }
      (merge job {
        status: "completed",
        completed-at: block-height,
        result-hash: (some result-hash)
      })
    )
    (ok true)
  )
)

;; Cancel a job
(define-public (cancel-job (job-id uint))
  (let ((job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get submitter job)) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq (get status job) "queued") (is-eq (get status job) "running")) ERR-INVALID-INPUT)

    (map-set jobs
      { job-id: job-id }
      (merge job { status: "cancelled" })
    )
    (ok true)
  )
)

;; Process payment for job
(define-public (process-job-payment (job-id uint) (amount uint))
  (let ((job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get submitter job)) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-INPUT)

    (map-set job-payments
      { job-id: job-id }
      {
        amount: amount,
        paid: true,
        refunded: false,
        payment-block: block-height
      }
    )
    (ok true)
  )
)

;; Schedule job on processor
(define-public (schedule-job (job-id uint) (time-slot uint))
  (let ((job (unwrap! (map-get? jobs { job-id: job-id }) ERR-JOB-NOT-FOUND)))
    (asserts! (is-eq (get status job) "queued") ERR-INVALID-INPUT)

    (map-set processor-schedule
      { processor-id: (get processor-id job), time-slot: time-slot }
      { job-id: job-id, duration: (get estimated-duration job) }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get job details
(define-read-only (get-job (job-id uint))
  (map-get? jobs { job-id: job-id })
)

;; Get job payment information
(define-read-only (get-job-payment (job-id uint))
  (map-get? job-payments { job-id: job-id })
)

;; Get jobs by submitter
(define-read-only (get-jobs-by-submitter (submitter principal))
  (ok "Query jobs by submitter - implementation depends on indexing")
)

;; Get queue position for job
(define-read-only (get-queue-position (job-id uint))
  (ok "Get queue position - implementation depends on queue management")
)

;; Get processor schedule
(define-read-only (get-processor-schedule (processor-id uint) (time-slot uint))
  (map-get? processor-schedule { processor-id: processor-id, time-slot: time-slot })
)

;; Get current queue size
(define-read-only (get-queue-size)
  (var-get queue-size)
)

;; Get total jobs submitted
(define-read-only (get-total-jobs)
  (- (var-get next-job-id) u1)
)

;; Check if job is completed
(define-read-only (is-job-completed (job-id uint))
  (match (map-get? jobs { job-id: job-id })
    job (is-eq (get status job) "completed")
    false
  )
)

;; Get job execution time
(define-read-only (get-job-execution-time (job-id uint))
  (match (map-get? jobs { job-id: job-id })
    job (if (and (> (get started-at job) u0) (> (get completed-at job) u0))
            (some (- (get completed-at job) (get started-at job)))
            none)
    none
  )
)

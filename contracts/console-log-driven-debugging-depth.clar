;; title: console-log-driven-debugging-depth
;; version: 1.0.0
;; summary: Tracks console.log statements vs actual logging framework usage
;; description: A smart contract that counts debugging statements and maintains
;; a record of "debug-first" development practices. Embraces the philosophy
;; of console-log-driven debugging over proper logging frameworks.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-statement (err u101))
(define-constant err-statement-not-found (err u102))
(define-constant err-invalid-developer (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-count (err u105))

;; data vars
(define-data-var total-console-logs uint u0)
(define-data-var total-logging-framework uint u0)
(define-data-var total-developers uint u0)
(define-data-var statement-counter uint u0)

;; data maps
(define-map debug-statements
  { statement-id: uint }
  {
    developer: principal,
    statement-type: (string-ascii 50),
    count: uint,
    file-path: (string-utf8 256),
    line-number: uint,
    timestamp: uint,
    is-active: bool
  }
)

(define-map developer-stats
  { developer: principal }
  {
    total-console-logs: uint,
    total-proper-logs: uint,
    files-touched: uint,
    last-debug-time: uint,
    debug-ratio: uint
  }
)

(define-map file-debug-count
  { file-path: (string-utf8 256) }
  { console-log-count: uint, proper-log-count: uint }
)

(define-map developer-registry
  { developer: principal }
  { is-registered: bool, registration-time: uint }
)

;; private functions
(define-private (calculate-ratio (console-logs uint) (proper-logs uint))
  (if (is-eq proper-logs u0)
    u100
    (/ (* console-logs u100) (+ console-logs proper-logs))
  )
)

(define-private (is-valid-statement-type (statement-type (string-ascii 50)))
  (or
    (is-eq statement-type "console.log")
    (is-eq statement-type "console.error")
    (is-eq statement-type "console.warn")
    (is-eq statement-type "console.debug")
    (is-eq statement-type "logger.info")
    (is-eq statement-type "logger.error")
    (is-eq statement-type "logger.warn")
  )
)

(define-private (is-console-log-type (statement-type (string-ascii 50)))
  (or
    (is-eq statement-type "console.log")
    (is-eq statement-type "console.error")
    (is-eq statement-type "console.warn")
    (is-eq statement-type "console.debug")
  )
)

(define-private (update-global-counters (is-console-log bool) (count uint))
  (begin
    (if is-console-log
      (var-set total-console-logs (+ (var-get total-console-logs) count))
      (var-set total-logging-framework (+ (var-get total-logging-framework) count))
    )
    true
  )
)

;; public functions
(define-public (register-developer)
  (let
    (
      (developer tx-sender)
      (existing (map-get? developer-registry { developer: developer }))
    )
    (if (is-some existing)
      err-already-exists
      (begin
        (map-set developer-registry
          { developer: developer }
          { is-registered: true, registration-time: stacks-block-height }
        )
        (map-set developer-stats
          { developer: developer }
          {
            total-console-logs: u0,
            total-proper-logs: u0,
            files-touched: u0,
            last-debug-time: stacks-block-height,
            debug-ratio: u0
          }
        )
        (var-set total-developers (+ (var-get total-developers) u1))
        (ok true)
      )
    )
  )
)

(define-public (add-debug-statement
    (statement-type (string-ascii 50))
    (count uint)
    (file-path (string-utf8 256))
    (line-number uint)
  )
  (let
    (
      (developer tx-sender)
      (statement-id (+ (var-get statement-counter) u1))
      (is-console (is-console-log-type statement-type))
      (dev-stats (default-to
        { total-console-logs: u0, total-proper-logs: u0, files-touched: u0, last-debug-time: u0, debug-ratio: u0 }
        (map-get? developer-stats { developer: developer })
      ))
      (file-stats (default-to
        { console-log-count: u0, proper-log-count: u0 }
        (map-get? file-debug-count { file-path: file-path })
      ))
    )
    (asserts! (is-valid-statement-type statement-type) err-invalid-statement)
    (asserts! (> count u0) err-invalid-count)
    (map-set debug-statements
      { statement-id: statement-id }
      {
        developer: developer,
        statement-type: statement-type,
        count: count,
        file-path: file-path,
        line-number: line-number,
        timestamp: stacks-block-height,
        is-active: true
      }
    )
    (map-set developer-stats
      { developer: developer }
      {
        total-console-logs: (if is-console
          (+ (get total-console-logs dev-stats) count)
          (get total-console-logs dev-stats)
        ),
        total-proper-logs: (if is-console
          (get total-proper-logs dev-stats)
          (+ (get total-proper-logs dev-stats) count)
        ),
        files-touched: (+ (get files-touched dev-stats) u1),
        last-debug-time: stacks-block-height,
        debug-ratio: (calculate-ratio
          (if is-console
            (+ (get total-console-logs dev-stats) count)
            (get total-console-logs dev-stats)
          )
          (if is-console
            (get total-proper-logs dev-stats)
            (+ (get total-proper-logs dev-stats) count)
          )
        )
      }
    )
    (map-set file-debug-count
      { file-path: file-path }
      {
        console-log-count: (if is-console
          (+ (get console-log-count file-stats) count)
          (get console-log-count file-stats)
        ),
        proper-log-count: (if is-console
          (get proper-log-count file-stats)
          (+ (get proper-log-count file-stats) count)
        )
      }
    )
    (update-global-counters is-console count)
    (var-set statement-counter statement-id)
    (ok statement-id)
  )
)

(define-public (deactivate-statement (statement-id uint))
  (let
    (
      (statement (map-get? debug-statements { statement-id: statement-id }))
    )
    (asserts! (is-some statement) err-statement-not-found)
    (asserts! (is-eq (get developer (unwrap-panic statement)) tx-sender) err-owner-only)
    (map-set debug-statements
      { statement-id: statement-id }
      (merge (unwrap-panic statement) { is-active: false })
    )
    (ok true)
  )
)

(define-public (update-statement-count (statement-id uint) (new-count uint))
  (let
    (
      (statement (map-get? debug-statements { statement-id: statement-id }))
    )
    (asserts! (is-some statement) err-statement-not-found)
    (asserts! (is-eq (get developer (unwrap-panic statement)) tx-sender) err-owner-only)
    (asserts! (> new-count u0) err-invalid-count)
    (map-set debug-statements
      { statement-id: statement-id }
      (merge (unwrap-panic statement) { count: new-count })
    )
    (ok true)
  )
)

;; read only functions
(define-read-only (get-statement (statement-id uint))
  (ok (map-get? debug-statements { statement-id: statement-id }))
)

(define-read-only (get-developer-stats (developer principal))
  (ok (map-get? developer-stats { developer: developer }))
)

(define-read-only (get-file-stats (file-path (string-utf8 256)))
  (ok (map-get? file-debug-count { file-path: file-path }))
)

(define-read-only (get-total-console-logs)
  (ok (var-get total-console-logs))
)

(define-read-only (get-total-logging-framework)
  (ok (var-get total-logging-framework))
)

(define-read-only (get-debug-ratio)
  (ok (calculate-ratio (var-get total-console-logs) (var-get total-logging-framework)))
)

(define-read-only (get-total-developers)
  (ok (var-get total-developers))
)

(define-read-only (get-statement-counter)
  (ok (var-get statement-counter))
)

(define-read-only (is-developer-registered (developer principal))
  (ok (is-some (map-get? developer-registry { developer: developer })))
)

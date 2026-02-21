;; title: commented-out-code-sediment-layers
;; version: 1.0.0
;; summary: Archaeological record of previous attempts preserved in comments
;; description: A smart contract that maintains historical code layers representing
;; different implementation attempts, all preserved in comments "just in case".
;; Tracks code archaeology and sediment layers of development history.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-layer (err u201))
(define-constant err-layer-not-found (err u202))
(define-constant err-invalid-file (err u203))
(define-constant err-already-exists (err u204))
(define-constant err-invalid-depth (err u205))
(define-constant err-unauthorized (err u206))

;; data vars
(define-data-var total-layers uint u0)
(define-data-var total-files uint u0)
(define-data-var total-comment-lines uint u0)
(define-data-var layer-counter uint u0)
(define-data-var deepest-layer-depth uint u0)

;; data maps
(define-map code-layers
  { layer-id: uint }
  {
    file-path: (string-utf8 256),
    layer-depth: uint,
    comment-lines: uint,
    creation-date: uint,
    last-modified: uint,
    developer: principal,
    reason: (string-utf8 512),
    is-active: bool,
    parent-layer-id: (optional uint)
  }
)

(define-map file-archaeology
  { file-path: (string-utf8 256) }
  {
    total-layers: uint,
    total-comment-lines: uint,
    deepest-depth: uint,
    first-layer-id: uint,
    last-layer-id: uint,
    active-layers: uint
  }
)

(define-map developer-archaeology
  { developer: principal }
  {
    total-layers-created: uint,
    total-comment-lines: uint,
    files-affected: uint,
    deepest-layer: uint,
    first-contribution: uint,
    last-contribution: uint
  }
)

(define-map layer-relationships
  { parent-layer-id: uint, child-layer-id: uint }
  { relationship-type: (string-ascii 50), created-at: uint }
)

(define-map file-registry
  { file-path: (string-utf8 256) }
  { is-registered: bool, registration-time: uint, owner: principal }
)

;; private functions
(define-private (calculate-archaeological-score (layers uint) (depth uint) (comment-lines uint))
  (+ (* layers u10) (* depth u5) (/ comment-lines u10))
)

(define-private (is-valid-depth (depth uint))
  (and (> depth u0) (<= depth u100))
)

(define-private (update-deepest-layer (new-depth uint))
  (begin
    (if (> new-depth (var-get deepest-layer-depth))
      (var-set deepest-layer-depth new-depth)
      true
    )
    true
  )
)

(define-private (increment-global-stats (comment-lines uint))
  (begin
    (var-set total-layers (+ (var-get total-layers) u1))
    (var-set total-comment-lines (+ (var-get total-comment-lines) comment-lines))
    true
  )
)

;; public functions
(define-public (register-file (file-path (string-utf8 256)))
  (let
    (
      (existing (map-get? file-registry { file-path: file-path }))
    )
    (if (is-some existing)
      err-already-exists
      (begin
        (map-set file-registry
          { file-path: file-path }
          { is-registered: true, registration-time: stacks-block-height, owner: tx-sender }
        )
        (var-set total-files (+ (var-get total-files) u1))
        (ok true)
      )
    )
  )
)

(define-public (add-code-layer
    (file-path (string-utf8 256))
    (layer-depth uint)
    (comment-lines uint)
    (reason (string-utf8 512))
    (parent-layer-id (optional uint))
  )
  (let
    (
      (developer tx-sender)
      (layer-id (+ (var-get layer-counter) u1))
      (file-arch (default-to
        { total-layers: u0, total-comment-lines: u0, deepest-depth: u0,
          first-layer-id: layer-id, last-layer-id: layer-id, active-layers: u0 }
        (map-get? file-archaeology { file-path: file-path })
      ))
      (dev-arch (default-to
        { total-layers-created: u0, total-comment-lines: u0, files-affected: u0,
          deepest-layer: u0, first-contribution: stacks-block-height, last-contribution: stacks-block-height }
        (map-get? developer-archaeology { developer: developer })
      ))
    )
    (asserts! (is-valid-depth layer-depth) err-invalid-depth)
    (asserts! (> comment-lines u0) err-invalid-layer)
    (map-set code-layers
      { layer-id: layer-id }
      {
        file-path: file-path,
        layer-depth: layer-depth,
        comment-lines: comment-lines,
        creation-date: stacks-block-height,
        last-modified: stacks-block-height,
        developer: developer,
        reason: reason,
        is-active: true,
        parent-layer-id: parent-layer-id
      }
    )
    (map-set file-archaeology
      { file-path: file-path }
      {
        total-layers: (+ (get total-layers file-arch) u1),
        total-comment-lines: (+ (get total-comment-lines file-arch) comment-lines),
        deepest-depth: (if (> layer-depth (get deepest-depth file-arch))
          layer-depth
          (get deepest-depth file-arch)
        ),
        first-layer-id: (get first-layer-id file-arch),
        last-layer-id: layer-id,
        active-layers: (+ (get active-layers file-arch) u1)
      }
    )
    (map-set developer-archaeology
      { developer: developer }
      {
        total-layers-created: (+ (get total-layers-created dev-arch) u1),
        total-comment-lines: (+ (get total-comment-lines dev-arch) comment-lines),
        files-affected: (+ (get files-affected dev-arch) u1),
        deepest-layer: (if (> layer-depth (get deepest-layer dev-arch))
          layer-depth
          (get deepest-layer dev-arch)
        ),
        first-contribution: (get first-contribution dev-arch),
        last-contribution: stacks-block-height
      }
    )
    (if (is-some parent-layer-id)
      (map-set layer-relationships
        { parent-layer-id: (unwrap-panic parent-layer-id), child-layer-id: layer-id }
        { relationship-type: "nested-sediment", created-at: stacks-block-height }
      )
      true
    )
    (update-deepest-layer layer-depth)
    (increment-global-stats comment-lines)
    (var-set layer-counter layer-id)
    (ok layer-id)
  )
)

(define-public (update-layer-reason (layer-id uint) (new-reason (string-utf8 512)))
  (let
    (
      (layer (map-get? code-layers { layer-id: layer-id }))
    )
    (asserts! (is-some layer) err-layer-not-found)
    (asserts! (is-eq (get developer (unwrap-panic layer)) tx-sender) err-unauthorized)
    (map-set code-layers
      { layer-id: layer-id }
      (merge (unwrap-panic layer)
        { reason: new-reason, last-modified: stacks-block-height }
      )
    )
    (ok true)
  )
)

(define-public (deactivate-layer (layer-id uint))
  (let
    (
      (layer (map-get? code-layers { layer-id: layer-id }))
      (file-path (get file-path (unwrap! layer err-layer-not-found)))
      (file-arch (unwrap! (map-get? file-archaeology { file-path: file-path }) err-invalid-file))
    )
    (asserts! (is-eq (get developer (unwrap-panic layer)) tx-sender) err-unauthorized)
    (map-set code-layers
      { layer-id: layer-id }
      (merge (unwrap-panic layer) { is-active: false, last-modified: stacks-block-height })
    )
    (map-set file-archaeology
      { file-path: file-path }
      (merge file-arch { active-layers: (- (get active-layers file-arch) u1) })
    )
    (ok true)
  )
)

(define-public (increase-comment-lines (layer-id uint) (additional-lines uint))
  (let
    (
      (layer (map-get? code-layers { layer-id: layer-id }))
      (current-lines (get comment-lines (unwrap! layer err-layer-not-found)))
    )
    (asserts! (is-eq (get developer (unwrap-panic layer)) tx-sender) err-unauthorized)
    (asserts! (> additional-lines u0) err-invalid-layer)
    (map-set code-layers
      { layer-id: layer-id }
      (merge (unwrap-panic layer)
        {
          comment-lines: (+ current-lines additional-lines),
          last-modified: stacks-block-height
        }
      )
    )
    (var-set total-comment-lines (+ (var-get total-comment-lines) additional-lines))
    (ok true)
  )
)

;; read only functions
(define-read-only (get-layer (layer-id uint))
  (ok (map-get? code-layers { layer-id: layer-id }))
)

(define-read-only (get-file-archaeology (file-path (string-utf8 256)))
  (ok (map-get? file-archaeology { file-path: file-path }))
)

(define-read-only (get-developer-archaeology (developer principal))
  (ok (map-get? developer-archaeology { developer: developer }))
)

(define-read-only (get-layer-relationship (parent-layer-id uint) (child-layer-id uint))
  (ok (map-get? layer-relationships
    { parent-layer-id: parent-layer-id, child-layer-id: child-layer-id }
  ))
)

(define-read-only (get-total-layers)
  (ok (var-get total-layers))
)

(define-read-only (get-total-files)
  (ok (var-get total-files))
)

(define-read-only (get-total-comment-lines)
  (ok (var-get total-comment-lines))
)

(define-read-only (get-deepest-layer-depth)
  (ok (var-get deepest-layer-depth))
)

(define-read-only (get-layer-counter)
  (ok (var-get layer-counter))
)

(define-read-only (calculate-file-score (file-path (string-utf8 256)))
  (let
    (
      (arch (map-get? file-archaeology { file-path: file-path }))
    )
    (if (is-some arch)
      (ok (calculate-archaeological-score
        (get total-layers (unwrap-panic arch))
        (get deepest-depth (unwrap-panic arch))
        (get total-comment-lines (unwrap-panic arch))
      ))
      (ok u0)
    )
  )
)

(define-read-only (is-file-registered (file-path (string-utf8 256)))
  (ok (is-some (map-get? file-registry { file-path: file-path })))
)

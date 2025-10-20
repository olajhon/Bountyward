;; Bountyward - Contributor Rewards Distribution for Stacks
;; Manages bounty streams and reward distributions to project contributors

;; Constants
(define-constant stream-admin tx-sender)
(define-constant err-admin-restricted (err u400))
(define-constant err-stream-not-found (err u401))
(define-constant err-stream-already-exists (err u402))
(define-constant err-invalid-weight (err u403))
(define-constant err-invalid-contributors (err u404))
(define-constant err-access-denied (err u405))
(define-constant err-funds-insufficient (err u406))
(define-constant err-reward-failed (err u407))
(define-constant err-reward-amount-invalid (err u408))

;; Data Variables
(define-data-var stream-id-counter uint u0)

;; Data Maps
(define-map bounty-streams
  uint
  {
    initiator: principal,
    project-title: (string-ascii 50),
    active-status: bool
  }
)

(define-map stream-contributors
  { stream-id: uint, contributor: principal }
  {
    weight: uint,
    rewards-claimed: uint
  }
)

(define-map initiator-streams
  { initiator: principal, stream-position: uint }
  uint
)

(define-map initiator-stream-count
  principal
  uint
)

;; Private Functions
(define-private (extract-weight (contributor-data { contributor: principal, weight: uint }))
  (get weight contributor-data)
)

(define-private (accumulate-weights (contributor-data { contributor: principal, weight: uint }) (total-weight uint))
  (+ total-weight (get weight contributor-data))
)

(define-private (validate-weight-sum (contributors (list 20 { contributor: principal, weight: uint })))
  (is-eq (fold accumulate-weights contributors u0) u10000)
)

(define-private (enroll-contributor (contributor-data { contributor: principal, weight: uint }) (state { stream-id: uint, enrolled: bool }))
  {
    stream-id: (get stream-id state),
    enrolled: (begin
      (map-set stream-contributors
        { stream-id: (get stream-id state), contributor: (get contributor contributor-data) }
        {
          weight: (get weight contributor-data),
          rewards-claimed: u0
        }
      )
      true
    )
  }
)

(define-private (process-reward 
  (contributor-data { contributor: principal, weight: uint })
  (state { stream-id: uint, bounty-pool: uint, rewarder: principal, processed: bool })
)
  (let
    (
      (contributor-wallet (get contributor contributor-data))
      (weight-value (get weight contributor-data))
      (reward-portion (compute-reward (get bounty-pool state) weight-value))
      (contributor-record (default-to 
        { weight: u0, rewards-claimed: u0 }
        (retrieve-contributor-data (get stream-id state) contributor-wallet)
      ))
    )
    {
      stream-id: (get stream-id state),
      bounty-pool: (get bounty-pool state),
      rewarder: (get rewarder state),
      processed: (if (> reward-portion u0)
        (match (stx-transfer? reward-portion (get rewarder state) contributor-wallet)
          transfer-ok (begin
            (map-set stream-contributors
              { stream-id: (get stream-id state), contributor: contributor-wallet }
              {
                weight: weight-value,
                rewards-claimed: (+ (get rewards-claimed contributor-record) reward-portion)
              }
            )
            true
          )
          transfer-err false
        )
        true
      )
    }
  )
)

;; Read-Only Functions
(define-read-only (retrieve-stream (stream-id uint))
  (map-get? bounty-streams stream-id)
)

(define-read-only (retrieve-contributor-data (stream-id uint) (contributor principal))
  (map-get? stream-contributors { stream-id: stream-id, contributor: contributor })
)

(define-read-only (retrieve-initiator-stream (initiator principal) (stream-position uint))
  (map-get? initiator-streams { initiator: initiator, stream-position: stream-position })
)

(define-read-only (retrieve-initiator-stream-count (initiator principal))
  (default-to u0 (map-get? initiator-stream-count initiator))
)

(define-read-only (get-stream-id-counter)
  (var-get stream-id-counter)
)

(define-read-only (compute-reward (bounty-pool uint) (weight-value uint))
  (/ (* bounty-pool weight-value) u10000)
)

;; Public Functions
(define-public (initialize-stream 
  (project-title (string-ascii 50))
  (contributors (list 20 { contributor: principal, weight: uint }))
)
  (let
    (
      (stream-id (var-get stream-id-counter))
      (initiator tx-sender)
      (initiator-count (retrieve-initiator-stream-count initiator))
    )
    ;; Validate contributors list is not empty
    (asserts! (> (len contributors) u0) err-invalid-contributors)
    
    ;; Validate weights sum to 100% (10000 basis points)
    (asserts! (validate-weight-sum contributors) err-invalid-weight)
    
    ;; Create the stream
    (map-set bounty-streams stream-id
      {
        initiator: initiator,
        project-title: project-title,
        active-status: true
      }
    )
    
    ;; Enroll all contributors using fold
    (fold enroll-contributor contributors { stream-id: stream-id, enrolled: true })
    
    ;; Track initiator's streams
    (map-set initiator-streams
      { initiator: initiator, stream-position: initiator-count }
      stream-id
    )
    
    (map-set initiator-stream-count initiator (+ initiator-count u1))
    
    ;; Increment counter
    (var-set stream-id-counter (+ stream-id u1))
    
    (ok stream-id)
  )
)

(define-public (release-rewards
  (stream-id uint)
  (contributors (list 20 { contributor: principal, weight: uint }))
)
  (let
    (
      (stream (unwrap! (retrieve-stream stream-id) err-stream-not-found))
      (bounty-pool (stx-get-balance tx-sender))
    )
    ;; Validate stream exists and is active
    (asserts! (get active-status stream) err-stream-not-found)
    
    ;; Validate bounty pool
    (asserts! (> bounty-pool u0) err-reward-amount-invalid)
    
    ;; Validate weights
    (asserts! (validate-weight-sum contributors) err-invalid-weight)
    
    ;; Process rewards for all contributors
    (ok (get processed (fold process-reward 
      contributors 
      { stream-id: stream-id, bounty-pool: bounty-pool, rewarder: tx-sender, processed: true }
    )))
  )
)

(define-public (release-rewards-fixed
  (stream-id uint)
  (bounty-pool uint)
  (contributors (list 20 { contributor: principal, weight: uint }))
)
  (let
    (
      (stream (unwrap! (retrieve-stream stream-id) err-stream-not-found))
    )
    ;; Validate stream exists and is active
    (asserts! (get active-status stream) err-stream-not-found)
    
    ;; Validate bounty pool
    (asserts! (> bounty-pool u0) err-reward-amount-invalid)
    
    ;; Validate rewarder has sufficient balance
    (asserts! (>= (stx-get-balance tx-sender) bounty-pool) err-funds-insufficient)
    
    ;; Validate weights
    (asserts! (validate-weight-sum contributors) err-invalid-weight)
    
    ;; Process rewards for all contributors
    (ok (get processed (fold process-reward 
      contributors 
      { stream-id: stream-id, bounty-pool: bounty-pool, rewarder: tx-sender, processed: true }
    )))
  )
)

(define-public (toggle-stream-status (stream-id uint))
  (let
    (
      (stream (unwrap! (retrieve-stream stream-id) err-stream-not-found))
    )
    ;; Only initiator can toggle
    (asserts! (is-eq tx-sender (get initiator stream)) err-access-denied)
    
    (ok (map-set bounty-streams stream-id
      (merge stream { active-status: (not (get active-status stream)) })
    ))
  )
)

(define-public (update-contributor-weight
  (stream-id uint)
  (contributor principal)
  (updated-weight uint)
)
  (let
    (
      (stream (unwrap! (retrieve-stream stream-id) err-stream-not-found))
      (contributor-data (unwrap! (retrieve-contributor-data stream-id contributor) err-stream-not-found))
    )
    ;; Only initiator can update
    (asserts! (is-eq tx-sender (get initiator stream)) err-access-denied)
    
    ;; Validate weight
    (asserts! (<= updated-weight u10000) err-invalid-weight)
    
    (ok (map-set stream-contributors
      { stream-id: stream-id, contributor: contributor }
      (merge contributor-data { weight: updated-weight })
    ))
  )
)
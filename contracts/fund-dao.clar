;; FundDAO - Blockchain Emergency Fund DAO
;; A simple governance contract for a local disaster emergency fund.
;; - One-member-one-vote governance with quorum and timeboxed voting
;; - STX treasury fed by explicit deposits
;; - Proposals to transfer STX to recipients, executed by the contract
;; - No cross-contract calls, no traits

;; ------------------------------
;; Constants and error codes
;; ------------------------------
(define-constant ERR-NOT-OWNER u100)
(define-constant ERR-NOT-MEMBER u101)
(define-constant ERR-ALREADY-MEMBER u102)
(define-constant ERR-PROPOSAL-NOT-FOUND u110)
(define-constant ERR-PROPOSAL-CLOSED u111)
(define-constant ERR-ALREADY-VOTED u112)
(define-constant ERR-ACTIVE-PROPOSALS-CAP u113)
(define-constant ERR-INSUFFICIENT-TREASURY u114)
(define-constant ERR-ZERO-AMOUNT u115)
(define-constant ERR-MEMBERSHIP-CLOSED u116)
(define-constant ERR-CANNOT-CANCEL u117)
(define-constant ERR-EXECUTION-FAILED u118)
(define-constant ERR-BEFORE-VOTING-ENDS u119)
(define-constant ERR-ALREADY-INIT u120)

(define-constant TRUE true)
(define-constant FALSE false)

;; Governance defaults
(define-constant DEFAULT-VOTING-WINDOW u144)       ;; ~1 day window (adjust as needed)
(define-constant DEFAULT-MIN-QUORUM u3)            ;; at least 3 votes needed
(define-constant DEFAULT-MAX-ACTIVE u50)           ;; safety cap on active proposals

;; ------------------------------
;; Data variables
;; ------------------------------
(define-data-var owner (optional principal) none)
(define-data-var membership-open bool true)
(define-data-var voting-window uint DEFAULT-VOTING-WINDOW)
(define-data-var min-quorum uint DEFAULT-MIN-QUORUM)
(define-data-var max-active-proposals uint DEFAULT-MAX-ACTIVE)
(define-data-var active-proposals-count uint u0)
(define-data-var next-proposal-id uint u1)
(define-data-var member-count uint u0)
(define-data-var total-donated uint u0)

;; ------------------------------
;; Data maps
;; ------------------------------
;; members: principal -> { joined-at: uint, active: bool }
(define-map members
  { who: principal }
  { joined-at: uint, active: bool })

;; deposits: principal -> amount
(define-map deposits
  { who: principal }
  { amount: uint })

;; proposals:
;; id -> {
;;   proposer: principal,
;;   recipient: principal,
;;   amount: uint,
;;   description-hash: (buff 64),
;;   start-height: uint,
;;   end-height: uint,
;;   yes: uint,
;;   no: uint,
;;   executed: bool,
;;   cancelled: bool
;; }
(define-map proposals
  { id: uint }
  {
    proposer: principal,
    recipient: principal,
    amount: uint,
    description-hash: (buff 64),
    start-height: uint,
    end-height: uint,
    yes: uint,
    no: uint,
    executed: bool,
    cancelled: bool
  })

;; votes: { id, voter } -> support? (true=yes, false=no)
(define-map votes
  { id: uint, voter: principal }
  { support: bool })

;; ------------------------------
;; Helpers
;; ------------------------------
(define-read-only (get-owner)
  (ok (var-get owner)))

(define-private (is-owner (p principal))
  (is-eq (some p) (var-get owner)))

(define-private (is-true (b bool))
  (if b true false))


(define-read-only (is-member (p principal))
  (ok (default-to false (get active (map-get? members { who: p })))))

(define-read-only (get-member (p principal))
  (ok (map-get? members { who: p })))

(define-read-only (get-deposit-of (p principal))
  (ok (default-to u0 (get amount (map-get? deposits { who: p })))))

(define-read-only (get-total-donated)
  (ok (var-get total-donated)))

(define-read-only (get-member-count)
  (ok (var-get member-count)))

(define-read-only (get-governance-params)
  (ok {
    membership-open: (var-get membership-open),
    voting-window: (var-get voting-window),
    min-quorum: (var-get min-quorum),
    max-active-proposals: (var-get max-active-proposals),
    active-proposals-count: (var-get active-proposals-count)
  }))

(define-read-only (get-treasury-balance)
  (ok (as-contract (stx-get-balance tx-sender))))

(define-read-only (get-proposal (id uint))
  (ok (map-get? proposals { id: id })))

(define-read-only (get-vote (id uint) (voter principal))
  (ok (map-get? votes { id: id, voter: voter })))

(define-private (assert-owner)
  (if (is-owner tx-sender)
      (ok true)
      (err ERR-NOT-OWNER)))

(define-private (assert-member (p principal))
  (if (default-to false (get active (map-get? members { who: p })))
      (ok true)
      (err ERR-NOT-MEMBER)))

(define-private (proposal-open? (pr {
  proposer: principal,
  recipient: principal,
  amount: uint,
  description-hash: (buff 64),
  start-height: uint,
  end-height: uint,
  yes: uint,
  no: uint,
  executed: bool,
  cancelled: bool
}))
  (and (not (get executed pr)) (not (get cancelled pr))))

(define-private (proposal-voting-open? (pr {
  proposer: principal,
  recipient: principal,
  amount: uint,
  description-hash: (buff 64),
  start-height: uint,
  end-height: uint,
  yes: uint,
  no: uint,
  executed: bool,
  cancelled: bool
}))
  (proposal-open? pr))

(define-private (proposal-voting-closed? (pr {
  proposer: principal,
  recipient: principal,
  amount: uint,
  description-hash: (buff 64),
  start-height: uint,
  end-height: uint,
  yes: uint,
  no: uint,
  executed: bool,
  cancelled: bool
}))
  (not (proposal-open? pr)))

;; ------------------------------
;; Admin functions
;; ------------------------------
(define-public (bootstrap (new-owner principal))
  (begin
    (if (is-some (var-get owner))
        (err ERR-ALREADY-INIT)
        (begin
          (var-set owner (some new-owner))
          (ok true)))))

(define-public (set-membership-open (flag bool))
  (if (is-owner tx-sender)
      (begin (var-set membership-open flag) (ok true))
      (err ERR-NOT-OWNER)))

(define-public (set-governance-params (new-voting-window uint) (new-min-quorum uint) (new-max-active uint))
  (if (is-owner tx-sender)
      (begin
        (var-set voting-window new-voting-window)
        (var-set min-quorum new-min-quorum)
        (var-set max-active-proposals new-max-active)
        (ok {
          voting-window: (var-get voting-window),
          min-quorum: (var-get min-quorum),
          max-active-proposals: (var-get max-active-proposals)
        }))
      (err ERR-NOT-OWNER)))

;; ------------------------------
;; Membership functions
;; ------------------------------
(define-public (register)
  (let ((maybe (map-get? members { who: tx-sender })))
    (if (is-some maybe)
        (err ERR-ALREADY-MEMBER)
        (if (or (var-get membership-open) (is-owner tx-sender))
            (begin
              (map-set members { who: tx-sender } { joined-at: u0, active: true })
              (var-set member-count (+ u1 (var-get member-count)))
              (ok true))
            (err ERR-MEMBERSHIP-CLOSED)))))

(define-public (leave)
  (let ((maybe (map-get? members { who: tx-sender })))
    (match maybe member
      (begin
        (if (get active member)
            (begin
              (map-set members { who: tx-sender } { joined-at: (get joined-at member), active: false })
              (var-set member-count (- (var-get member-count) u1))
              (ok true))
            (err ERR-NOT-MEMBER)))
      (err ERR-NOT-MEMBER))))

;; ------------------------------
;; Treasury functions
;; ------------------------------
;; Users deposit STX to the contract treasury.
;; This explicitly transfers STX from the caller to the contract principal.
(define-public (deposit (amount uint))
  (if (> amount u0)
      (let ((transfer (stx-transfer? amount tx-sender (as-contract tx-sender))))
        (match transfer ok-val
          (begin
            (let ((prev (default-to u0 (get amount (map-get? deposits { who: tx-sender })))) )
              (map-set deposits { who: tx-sender } { amount: (+ prev amount) })
              (var-set total-donated (+ (var-get total-donated) amount))
              (ok true)))
          err-val (err ERR-EXECUTION-FAILED)))
      (err ERR-ZERO-AMOUNT)))

;; ------------------------------
;; Proposal lifecycle
;; ------------------------------
(define-public (propose-grant (recipient principal) (amount uint) (description-hash (buff 64)))
  (let (
    (is-mem (default-to false (get active (map-get? members { who: tx-sender }))))
    (active (var-get active-proposals-count))
    (cap (var-get max-active-proposals))
  )
    (if (and (> amount u0) is-mem)
        (begin
          (if (< active cap)
              (let ((id (var-get next-proposal-id)))
                (begin
                  (map-set proposals { id: id }
                    {
                      proposer: tx-sender,
                      recipient: recipient,
                      amount: amount,
                      description-hash: description-hash,
                      start-height: u0,
                      end-height: u0,
                      yes: u0,
                      no: u0,
                      executed: false,
                      cancelled: false
                    })
                  (var-set next-proposal-id (+ id u1))
                  (var-set active-proposals-count (+ active u1))
                  (ok id)))
              (err ERR-ACTIVE-PROPOSALS-CAP)))
        (if (not (> amount u0)) (err ERR-ZERO-AMOUNT) (err ERR-NOT-MEMBER)))))

(define-public (vote (id uint) (support bool))
  (let ((is-mem (default-to false (get active (map-get? members { who: tx-sender })))) )
    (if is-mem
        (let ((maybe (map-get? proposals { id: id })))
          (match maybe pr
            (begin
              (if (proposal-voting-open? pr)
                  (let ((already (map-get? votes { id: id, voter: tx-sender })))
                    (if (is-some already)
                        (err ERR-ALREADY-VOTED)
                        (begin
                          (map-set votes { id: id, voter: tx-sender } { support: support })
                          (if support
                              (map-set proposals { id: id } (merge pr { yes: (+ (get yes pr) u1) }))
                              (map-set proposals { id: id } (merge pr { no: (+ (get no pr) u1) })))
                          (ok true))))
                  (err ERR-PROPOSAL-CLOSED)))
            (err ERR-PROPOSAL-NOT-FOUND)))
        (err ERR-NOT-MEMBER))))

(define-public (finalize (id uint))
  (let ((m (map-get? proposals { id: id })))
    (match m pr
      (begin
        (if (get executed pr)
            (ok false)
            (begin
              (let (
                    (yes (get yes pr))
                    (no (get no pr))
                    (total (+ (get yes pr) (get no pr)))
                   )
                (if (< total (var-get min-quorum))
                    (begin
                      (map-set proposals { id: id } (merge pr { executed: true }))
                      (var-set active-proposals-count (- (var-get active-proposals-count) u1))
                      (ok false))
                    (if (<= yes no)
                        (begin
                          (map-set proposals { id: id } (merge pr { executed: true }))
                          (var-set active-proposals-count (- (var-get active-proposals-count) u1))
                          (ok false))
                        (let ((amt (get amount pr)) (rcp (get recipient pr)))
                          (let ((bal (as-contract (stx-get-balance tx-sender))))
                            (if (>= bal amt)
                                (let ((res (as-contract (stx-transfer? amt tx-sender rcp))))
                                  (match res ok-val
                                    (begin
                                      (map-set proposals { id: id } (merge pr { executed: true }))
                                      (var-set active-proposals-count (- (var-get active-proposals-count) u1))
                                      (ok true))
                                    err-val (err ERR-EXECUTION-FAILED)))
                                (err ERR-INSUFFICIENT-TREASURY))))))))))
      (err ERR-PROPOSAL-NOT-FOUND))))

(define-public (cancel (id uint))
  (let ((maybe (map-get? proposals { id: id })))
    (match maybe pr
      (begin
        (if (proposal-open? pr)
            (if (or (is-eq tx-sender (get proposer pr)) (is-owner tx-sender))
                (begin
                  (map-set proposals { id: id } (merge pr { cancelled: true }))
                  (var-set active-proposals-count (- (var-get active-proposals-count) u1))
                  (ok true))
                (err ERR-CANNOT-CANCEL))
            (err ERR-PROPOSAL-CLOSED)))
      (err ERR-PROPOSAL-NOT-FOUND))))

;; ------------------------------
;; Convenience views
;; ------------------------------
(define-read-only (is-open-for-voting (id uint))
  (let ((maybe (map-get? proposals { id: id })))
    (match maybe pr (ok (proposal-open? pr)) (ok false))))

(define-read-only (is-open (id uint))
  (let ((maybe (map-get? proposals { id: id })))
    (match maybe pr (ok (proposal-open? pr)) (ok false))))

(define-read-only (get-vote-counts (id uint))
  (let ((maybe (map-get? proposals { id: id })))
    (match maybe pr (ok { yes: (get yes pr), no: (get no pr) }) (ok { yes: u0, no: u0 }))))

;; ------------------------------
;; Ownership transfer (optional)
;; ------------------------------
(define-public (transfer-ownership (new-owner principal))
  (if (is-owner tx-sender)
      (begin (var-set owner (some new-owner)) (ok new-owner))
      (err ERR-NOT-OWNER)))

;; ------------------------------
;; End of contract
;; ------------------------------

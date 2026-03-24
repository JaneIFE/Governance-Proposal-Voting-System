;; ChainBallot: Governance Voting Protocol
;; Full proposal lifecycle with snapshot voting

;; Setup

(define-constant ADMIN tx-sender)
(define-constant MIN-WEIGHT-TO-PROPOSE u1000000)  ;; 1 governance token (6 dp)

;; Lifecycle state codes
(define-constant STATE-ACTIVE u1)
(define-constant STATE-CLOSED u2)
(define-constant STATE-ENACTED u3)
(define-constant STATE-REJECTED u4)

(define-constant ERR-WEIGHT-TOO-LOW (err u300))
(define-constant ERR-BAD-PROPOSAL (err u301))
(define-constant ERR-NOT-ACTIVE (err u302))
(define-constant ERR-PERIOD-OPEN (err u303))
(define-constant ERR-PERIOD-CLOSED (err u304))
(define-constant ERR-DOUBLE-BALLOT (err u305))
(define-constant ERR-NOT-ADMIN (err u306))
(define-constant ERR-NOT-CLOSED (err u307))
(define-constant ERR-ZERO-WEIGHT (err u308))

;; Storage

(define-map proposals
    uint
    {
        author: principal,
        title: (string-utf8 120),
        body-hash: (buff 32),
        yes-tally: uint,
        no-tally: uint,
        abstain-tally: uint,
        total-snapshot: uint,   ;; total supply at submission
        period-end: uint,
        state: uint
    }
)

;; Ballot: (proposal-id, voter)  choice (u1=yes, u2=no, u3=abstain)
(define-map ballots
    { pid: uint, voter: principal }
    { choice: uint, weight: uint }
)

(define-data-var next-pid uint u1)

;; Read-Only

(define-read-only (get-proposal (pid uint))
    (map-get? proposals pid)
)

(define-read-only (get-ballot (pid uint) (voter principal))
    (map-get? ballots { pid: pid, voter: voter })
)

(define-read-only (get-proposal-state (pid uint))
    (match (map-get? proposals pid)
        p (ok (get state p))
        (err ERR-BAD-PROPOSAL)
    )
)

(define-read-only (voting-open (pid uint))
    (match (map-get? proposals pid)
        p (and
            (is-eq (get state p) STATE-ACTIVE)
            (<= block-height (get period-end p)))
        false
    )
)

;; Public Functions

;; Submit and activate a proposal
;; caller-weight: governance token balance of caller (externally provided)
;; total-supply: snapshot of total supply
(define-public (open-proposal
    (title (string-utf8 120))
    (body-hash (buff 32))
    (voting-blocks uint)
    (caller-weight uint)
    (total-supply uint))
    (begin
        (asserts! (>= caller-weight MIN-WEIGHT-TO-PROPOSE) ERR-WEIGHT-TOO-LOW)
        (asserts! (> voting-blocks u0) ERR-PERIOD-CLOSED)
        (asserts! (> total-supply u0) ERR-ZERO-WEIGHT)
        (let ((pid (var-get next-pid)))
            (map-set proposals pid
                {
                    author: tx-sender,
                    title: title,
                    body-hash: body-hash,
                    yes-tally: u0,
                    no-tally: u0,
                    abstain-tally: u0,
                    total-snapshot: total-supply,
                    period-end: (+ block-height voting-blocks),
                    state: STATE-ACTIVE
                }
            )
            (var-set next-pid (+ pid u1))
            (ok pid)
        )
    )
)

;; Cast a ballot
;; choice: u1=yes, u2=no, u3=abstain
;; weight: voter's token balance at proposal creation
(define-public (vote (pid uint) (choice uint) (weight uint))
    (let ((p (unwrap! (map-get? proposals pid) ERR-BAD-PROPOSAL)))
        (asserts! (is-eq (get state p) STATE-ACTIVE) ERR-NOT-ACTIVE)
        (asserts! (<= block-height (get period-end p)) ERR-PERIOD-CLOSED)
        (asserts! (> weight u0) ERR-ZERO-WEIGHT)
        (asserts! (is-none (map-get? ballots { pid: pid, voter: tx-sender })) ERR-DOUBLE-BALLOT)
        (asserts! (or (is-eq choice u1) (is-eq choice u2) (is-eq choice u3)) ERR-WEIGHT-TOO-LOW)
        (map-set ballots { pid: pid, voter: tx-sender } { choice: choice, weight: weight })
        (map-set proposals pid
            (if (is-eq choice u1)
                (merge p { yes-tally: (+ (get yes-tally p) weight) })
                (if (is-eq choice u2)
                    (merge p { no-tally: (+ (get no-tally p) weight) })
                    (merge p { abstain-tally: (+ (get abstain-tally p) weight) })
                )
            )
        )
        (ok true)
    )
)

;; Seal votes can be called by anyone once period ends
(define-public (close-voting (pid uint))
    (let ((p (unwrap! (map-get? proposals pid) ERR-BAD-PROPOSAL)))
        (asserts! (is-eq (get state p) STATE-ACTIVE) ERR-NOT-ACTIVE)
        (asserts! (> block-height (get period-end p)) ERR-PERIOD-OPEN)
        (map-set proposals pid (merge p { state: STATE-CLOSED }))
        (ok true)
    )
)

;; Admin enacts a closed proposal that passed
(define-public (enact (pid uint))
    (let ((p (unwrap! (map-get? proposals pid) ERR-BAD-PROPOSAL)))
        (asserts! (is-eq tx-sender ADMIN) ERR-NOT-ADMIN)
        (asserts! (is-eq (get state p) STATE-CLOSED) ERR-NOT-CLOSED)
        (map-set proposals pid (merge p { state: STATE-ENACTED }))
        (ok true)
    )
)

;; Admin rejects a closed proposal that failed
(define-public (reject (pid uint))
    (let ((p (unwrap! (map-get? proposals pid) ERR-BAD-PROPOSAL)))
        (asserts! (is-eq tx-sender ADMIN) ERR-NOT-ADMIN)
        (asserts! (is-eq (get state p) STATE-CLOSED) ERR-NOT-CLOSED)
        (map-set proposals pid (merge p { state: STATE-REJECTED }))
        (ok true)
    )
)

;; Early close if quorum reached (e.g. >50% participation)
(define-public (early-close (pid uint) (quorum-bps uint))
    (let ((p (unwrap! (map-get? proposals pid) ERR-BAD-PROPOSAL)))
        (asserts! (is-eq (get state p) STATE-ACTIVE) ERR-NOT-ACTIVE)
        
        (let (
            (total-votes (+ (get yes-tally p) (+ (get no-tally p) (get abstain-tally p))))
            (required (/ (* (get total-snapshot p) quorum-bps) u10000))
        )
            (asserts! (>= total-votes required) ERR-PERIOD-OPEN)
            (map-set proposals pid (merge p { state: STATE-CLOSED }))
            (ok true)
        )
    )
)

;; Get results with percentages (scaled by 10000 = 100.00%)
(define-read-only (get-results (pid uint))
    (match (map-get? proposals pid)
        p
        (let (
            (total (+ (get yes-tally p) (+ (get no-tally p) (get abstain-tally p))))
        )
            (if (> total u0)
                (ok {
                    yes: (get yes-tally p),
                    no: (get no-tally p),
                    abstain: (get abstain-tally p),
                    yes-bps: (/ (* (get yes-tally p) u10000) total),
                    no-bps: (/ (* (get no-tally p) u10000) total),
                    abstain-bps: (/ (* (get abstain-tally p) u10000) total)
                })
                (ok {
                    yes: u0,
                    no: u0,
                    abstain: u0,
                    yes-bps: u0,
                    no-bps: u0,
                    abstain-bps: u0
                })
            )
        )
        (err ERR-BAD-PROPOSAL)
    )
)
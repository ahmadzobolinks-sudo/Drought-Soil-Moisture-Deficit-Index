;; Crop Payouts Contract
;; Triggers indemnity when deficits persist through critical phenophases

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-policy-exists (err u301))
(define-constant err-no-policy (err u302))
(define-constant err-insufficient-funds (err u303))
(define-constant err-policy-expired (err u304))
(define-constant err-policy-inactive (err u305))
(define-constant err-invalid-amount (err u306))
(define-constant err-claim-exists (err u307))
(define-constant err-no-claim (err u308))
(define-constant err-unauthorized (err u309))

;; Policy status
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-claimed u3)
(define-constant status-cancelled u4)

;; Payout tiers based on severity
(define-constant payout-tier-mild u25)      ;; 25% of coverage
(define-constant payout-tier-moderate u50)  ;; 50% of coverage
(define-constant payout-tier-severe u75)    ;; 75% of coverage
(define-constant payout-tier-extreme u100)  ;; 100% of coverage

;; Data Variables
(define-data-var total-policies uint u0)
(define-data-var total-claims uint u0)
(define-data-var total-payouts uint u0)
(define-data-var reserve-pool uint u0)
(define-data-var premium-pool uint u0)

;; Insurance policies
(define-map policies
    { policy-id: uint }
    {
        holder: principal,
        location-id: uint,
        coverage-amount: uint,
        premium-paid: uint,
        start-dekad: uint,
        start-year: uint,
        end-dekad: uint,
        end-year: uint,
        phenophase: uint,
        trigger-threshold: uint,
        duration-requirement: uint,
        status: uint,
        created-at: uint
    }
)

;; Policy holder index
(define-map holder-policies
    { holder: principal, policy-id: uint }
    bool
)

;; Claims tracking
(define-map claims
    { claim-id: uint }
    {
        policy-id: uint,
        holder: principal,
        severity: uint,
        deficit-duration: uint,
        payout-amount: uint,
        processed: bool,
        approved: bool,
        filed-at: uint,
        processed-at: uint
    }
)

;; Payout history
(define-map payout-history
    { policy-id: uint, payout-id: uint }
    {
        amount: uint,
        severity: uint,
        timestamp: uint,
        claim-id: uint
    }
)

;; Premium contributions
(define-map premium-ledger
    { holder: principal }
    {
        total-paid: uint,
        policy-count: uint,
        last-payment: uint
    }
)

;; Read-only functions

(define-read-only (get-policy (policy-id uint))
    (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-claim (claim-id uint))
    (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-payout-record (policy-id uint) (payout-id uint))
    (map-get? payout-history { policy-id: policy-id, payout-id: payout-id })
)

(define-read-only (get-premium-ledger (holder principal))
    (map-get? premium-ledger { holder: holder })
)

(define-read-only (has-policy (holder principal) (policy-id uint))
    (default-to false (map-get? holder-policies { holder: holder, policy-id: policy-id }))
)

(define-read-only (get-total-policies)
    (var-get total-policies)
)

(define-read-only (get-total-claims)
    (var-get total-claims)
)

(define-read-only (get-reserve-pool)
    (var-get reserve-pool)
)

(define-read-only (get-premium-pool)
    (var-get premium-pool)
)

;; Calculate payout amount based on severity
(define-read-only (calculate-payout (coverage uint) (severity uint))
    (if (is-eq severity u4)
        (/ (* coverage payout-tier-extreme) u100)
        (if (is-eq severity u3)
            (/ (* coverage payout-tier-severe) u100)
            (if (is-eq severity u2)
                (/ (* coverage payout-tier-moderate) u100)
                (if (is-eq severity u1)
                    (/ (* coverage payout-tier-mild) u100)
                    u0
                )
            )
        )
    )
)

;; Public functions

;; Register new policy
(define-public (register-policy
    (policy-id uint)
    (holder principal)
    (location-id uint)
    (coverage uint)
    (premium uint)
    (start-dekad uint)
    (start-year uint)
    (end-dekad uint)
    (end-year uint)
    (phenophase uint)
    (trigger-threshold uint)
    (duration-requirement uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (map-get? policies { policy-id: policy-id })) err-policy-exists)
        (asserts! (> coverage u0) err-invalid-amount)
        (asserts! (> premium u0) err-invalid-amount)
        
        (map-set policies
            { policy-id: policy-id }
            {
                holder: holder,
                location-id: location-id,
                coverage-amount: coverage,
                premium-paid: premium,
                start-dekad: start-dekad,
                start-year: start-year,
                end-dekad: end-dekad,
                end-year: end-year,
                phenophase: phenophase,
                trigger-threshold: trigger-threshold,
                duration-requirement: duration-requirement,
                status: status-active,
                created-at: stacks-block-height
            }
        )
        
        (map-set holder-policies { holder: holder, policy-id: policy-id } true)
        
        ;; Update premium ledger
        (match (map-get? premium-ledger { holder: holder })
            ledger-data (map-set premium-ledger
                { holder: holder }
                {
                    total-paid: (+ (get total-paid ledger-data) premium),
                    policy-count: (+ (get policy-count ledger-data) u1),
                    last-payment: stacks-block-height
                }
            )
            (map-set premium-ledger
                { holder: holder }
                {
                    total-paid: premium,
                    policy-count: u1,
                    last-payment: stacks-block-height
                }
            )
        )
        
        (var-set premium-pool (+ (var-get premium-pool) premium))
        (var-set total-policies (+ (var-get total-policies) u1))
        (ok true)
    )
)

;; File a claim
(define-public (file-claim
    (claim-id uint)
    (policy-id uint)
    (severity uint)
    (deficit-duration uint))
    (let
        (
            (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-no-policy))
        )
        (asserts! (is-eq tx-sender (get holder policy-data)) err-unauthorized)
        (asserts! (is-eq (get status policy-data) status-active) err-policy-inactive)
        (asserts! (is-none (map-get? claims { claim-id: claim-id })) err-claim-exists)
        (asserts! (>= deficit-duration (get duration-requirement policy-data)) err-unauthorized)
        
        (let
            (
                (payout (calculate-payout (get coverage-amount policy-data) severity))
            )
            (map-set claims
                { claim-id: claim-id }
                {
                    policy-id: policy-id,
                    holder: tx-sender,
                    severity: severity,
                    deficit-duration: deficit-duration,
                    payout-amount: payout,
                    processed: false,
                    approved: false,
                    filed-at: stacks-block-height,
                    processed-at: u0
                }
            )
            (var-set total-claims (+ (var-get total-claims) u1))
            (ok payout)
        )
    )
)

;; Process and approve claim
(define-public (process-claim (claim-id uint) (approved bool))
    (let
        (
            (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) err-no-claim))
            (policy-data (unwrap! (map-get? policies { policy-id: (get policy-id claim-data) }) err-no-policy))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (get processed claim-data)) err-unauthorized)
        
        ;; Mark claim as processed first
        (map-set claims
            { claim-id: claim-id }
            (merge claim-data {
                processed: true,
                approved: approved,
                processed-at: stacks-block-height
            })
        )
        
        (if approved
            (begin
                (asserts! (>= (var-get premium-pool) (get payout-amount claim-data)) err-insufficient-funds)
                
                ;; Execute payout
                (var-set premium-pool (- (var-get premium-pool) (get payout-amount claim-data)))
                (var-set total-payouts (+ (var-get total-payouts) (get payout-amount claim-data)))
                
                ;; Update policy status
                (map-set policies
                    { policy-id: (get policy-id claim-data) }
                    (merge policy-data { status: status-claimed })
                )
                
                ;; Record payout
                (map-set payout-history
                    { policy-id: (get policy-id claim-data), payout-id: claim-id }
                    {
                        amount: (get payout-amount claim-data),
                        severity: (get severity claim-data),
                        timestamp: stacks-block-height,
                        claim-id: claim-id
                    }
                )
                (ok true)
            )
            (ok false)
        )
    )
)

;; Add funds to reserve pool
(define-public (fund-reserve (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-amount)
        (var-set reserve-pool (+ (var-get reserve-pool) amount))
        (ok true)
    )
)

;; Cancel policy
(define-public (cancel-policy (policy-id uint))
    (let
        (
            (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-no-policy))
        )
        (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get holder policy-data))) err-unauthorized)
        (asserts! (is-eq (get status policy-data) status-active) err-policy-inactive)
        
        (map-set policies
            { policy-id: policy-id }
            (merge policy-data { status: status-cancelled })
        )
        (ok true)
    )
)

;; Transfer reserve to premium pool
(define-public (allocate-reserves (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= (var-get reserve-pool) amount) err-insufficient-funds)
        (var-set reserve-pool (- (var-get reserve-pool) amount))
        (var-set premium-pool (+ (var-get premium-pool) amount))
        (ok true)
    )
)


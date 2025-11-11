;; Anomaly Engine Contract
;; Computes SPI/SSMI anomalies by dekad and crop calendar

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-no-baseline (err u201))
(define-constant err-invalid-dekad (err u202))
(define-constant err-invalid-severity (err u203))
(define-constant err-no-data (err u204))
(define-constant err-invalid-phenophase (err u205))

;; Severity levels
(define-constant severity-normal u0)
(define-constant severity-mild u1)
(define-constant severity-moderate u2)
(define-constant severity-severe u3)
(define-constant severity-extreme u4)

;; Phenophase stages
(define-constant phase-planting u1)
(define-constant phase-vegetative u2)
(define-constant phase-flowering u3)
(define-constant phase-maturation u4)

;; Threshold multipliers for standard deviations
(define-constant threshold-mild-deficit u50)    ;; -0.5 SD
(define-constant threshold-moderate-deficit u100) ;; -1.0 SD
(define-constant threshold-severe-deficit u150)   ;; -1.5 SD
(define-constant threshold-extreme-deficit u200)  ;; -2.0 SD

;; Data Variables
(define-data-var anomaly-count uint u0)
(define-data-var alert-count uint u0)
(define-data-var total-locations uint u0)

;; Computed anomaly data
(define-map soil-moisture-anomalies
    { location-id: uint, dekad: uint, year: uint }
    {
        observed-vwc: uint,
        baseline-vwc: uint,
        anomaly-value: int,
        severity: uint,
        z-score: int,
        timestamp: uint
    }
)

;; SPI/SSMI index calculations
(define-map drought-indices
    { location-id: uint, dekad: uint, year: uint }
    {
        spi: int,
        ssmi: int,
        combined-index: int,
        trend: int,
        computed-at: uint
    }
)

;; Phenophase-specific thresholds
(define-map phenophase-thresholds
    { location-id: uint, phenophase: uint }
    {
        critical-vwc: uint,
        duration-threshold: uint,
        impact-multiplier: uint
    }
)

;; Active drought alerts
(define-map drought-alerts
    { location-id: uint, alert-id: uint }
    {
        severity: uint,
        start-dekad: uint,
        start-year: uint,
        duration: uint,
        phenophase: uint,
        active: bool,
        last-updated: uint
    }
)

;; Dekad-to-phenophase mapping for crop calendar
(define-map crop-calendar
    { location-id: uint, dekad: uint }
    {
        phenophase: uint,
        crop-type: uint
    }
)

;; Read-only functions

(define-read-only (get-anomaly (location-id uint) (dekad uint) (year uint))
    (map-get? soil-moisture-anomalies { location-id: location-id, dekad: dekad, year: year })
)

(define-read-only (get-drought-index (location-id uint) (dekad uint) (year uint))
    (map-get? drought-indices { location-id: location-id, dekad: dekad, year: year })
)

(define-read-only (get-phenophase-threshold (location-id uint) (phenophase uint))
    (map-get? phenophase-thresholds { location-id: location-id, phenophase: phenophase })
)

(define-read-only (get-drought-alert (location-id uint) (alert-id uint))
    (map-get? drought-alerts { location-id: location-id, alert-id: alert-id })
)

(define-read-only (get-crop-calendar (location-id uint) (dekad uint))
    (map-get? crop-calendar { location-id: location-id, dekad: dekad })
)

(define-read-only (get-anomaly-count)
    (var-get anomaly-count)
)

(define-read-only (get-alert-count)
    (var-get alert-count)
)

;; Calculate severity from z-score
(define-read-only (calculate-severity (z-score int))
    (if (<= z-score (* -1 (to-int threshold-extreme-deficit)))
        severity-extreme
        (if (<= z-score (* -1 (to-int threshold-severe-deficit)))
            severity-severe
            (if (<= z-score (* -1 (to-int threshold-moderate-deficit)))
                severity-moderate
                (if (<= z-score (* -1 (to-int threshold-mild-deficit)))
                    severity-mild
                    severity-normal
                )
            )
        )
    )
)

;; Public functions

;; Compute anomaly for a location and dekad
(define-public (compute-anomaly 
    (location-id uint)
    (dekad uint)
    (year uint)
    (observed-vwc uint)
    (baseline-vwc uint)
    (std-deviation uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (and (>= dekad u1) (<= dekad u36)) err-invalid-dekad)
        
        (let
            (
                (anomaly (- (to-int observed-vwc) (to-int baseline-vwc)))
                (z-score (if (> std-deviation u0)
                            (/ (* anomaly 100) (to-int std-deviation))
                            0))
                (severity-level (calculate-severity z-score))
            )
            (map-set soil-moisture-anomalies
                { location-id: location-id, dekad: dekad, year: year }
                {
                    observed-vwc: observed-vwc,
                    baseline-vwc: baseline-vwc,
                    anomaly-value: anomaly,
                    severity: severity-level,
                    z-score: z-score,
                    timestamp: stacks-block-height
                }
            )
            (var-set anomaly-count (+ (var-get anomaly-count) u1))
            (ok severity-level)
        )
    )
)

;; Calculate drought indices (SPI/SSMI)
(define-public (calculate-indices
    (location-id uint)
    (dekad uint)
    (year uint)
    (spi-value int)
    (ssmi-value int))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (let
            (
                (combined (/ (+ spi-value ssmi-value) 2))
                (trend (- ssmi-value spi-value))
            )
            (map-set drought-indices
                { location-id: location-id, dekad: dekad, year: year }
                {
                    spi: spi-value,
                    ssmi: ssmi-value,
                    combined-index: combined,
                    trend: trend,
                    computed-at: stacks-block-height
                }
            )
            (ok combined)
        )
    )
)

;; Set phenophase-specific thresholds
(define-public (set-phenophase-threshold
    (location-id uint)
    (phenophase uint)
    (critical-vwc uint)
    (duration uint)
    (multiplier uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (and (>= phenophase phase-planting) (<= phenophase phase-maturation)) err-invalid-phenophase)
        (map-set phenophase-thresholds
            { location-id: location-id, phenophase: phenophase }
            {
                critical-vwc: critical-vwc,
                duration-threshold: duration,
                impact-multiplier: multiplier
            }
        )
        (ok true)
    )
)

;; Trigger drought alert
(define-public (trigger-alert
    (location-id uint)
    (alert-id uint)
    (severity-level uint)
    (start-dekad uint)
    (start-year uint)
    (phenophase uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (and (>= severity-level severity-mild) (<= severity-level severity-extreme)) err-invalid-severity)
        (map-set drought-alerts
            { location-id: location-id, alert-id: alert-id }
            {
                severity: severity-level,
                start-dekad: start-dekad,
                start-year: start-year,
                duration: u1,
                phenophase: phenophase,
                active: true,
                last-updated: stacks-block-height
            }
        )
        (var-set alert-count (+ (var-get alert-count) u1))
        (ok true)
    )
)

;; Update alert duration
(define-public (update-alert-duration (location-id uint) (alert-id uint) (additional-dekads uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? drought-alerts { location-id: location-id, alert-id: alert-id })
            alert-data (begin
                (map-set drought-alerts
                    { location-id: location-id, alert-id: alert-id }
                    (merge alert-data {
                        duration: (+ (get duration alert-data) additional-dekads),
                        last-updated: stacks-block-height
                    })
                )
                (ok true)
            )
            err-no-data
        )
    )
)

;; Deactivate alert
(define-public (deactivate-alert (location-id uint) (alert-id uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? drought-alerts { location-id: location-id, alert-id: alert-id })
            alert-data (begin
                (map-set drought-alerts
                    { location-id: location-id, alert-id: alert-id }
                    (merge alert-data { active: false, last-updated: stacks-block-height })
                )
                (ok true)
            )
            err-no-data
        )
    )
)

;; Set crop calendar mapping
(define-public (set-crop-calendar (location-id uint) (dekad uint) (phenophase uint) (crop-type uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (and (>= dekad u1) (<= dekad u36)) err-invalid-dekad)
        (map-set crop-calendar
            { location-id: location-id, dekad: dekad }
            {
                phenophase: phenophase,
                crop-type: crop-type
            }
        )
        (ok true)
    )
)


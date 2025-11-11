;; SMC Oracle Contract
;; Assimilates SMAP/SMOS + in-situ probes for volumetric water content

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-source (err u101))
(define-constant err-invalid-reading (err u102))
(define-constant err-data-exists (err u103))
(define-constant err-no-data (err u104))
(define-constant err-unauthorized-oracle (err u105))

;; Data source types
(define-constant source-smap u1)
(define-constant source-smos u2)
(define-constant source-insitu u3)

;; Quality flags
(define-constant quality-good u1)
(define-constant quality-fair u2)
(define-constant quality-poor u3)

;; Data Variables
(define-data-var oracle-count uint u0)
(define-data-var reading-count uint u0)
(define-data-var min-quality-threshold uint quality-fair)

;; Oracle registry - authorized data providers
(define-map oracles
    principal
    {
        active: bool,
        data-source: uint,
        submissions: uint,
        last-update: uint
    }
)

;; Soil moisture readings storage
(define-map moisture-readings
    { location-id: uint, dekad: uint, year: uint }
    {
        volumetric-water-content: uint,
        depth-cm: uint,
        quality: uint,
        source: uint,
        timestamp: uint,
        oracle: principal
    }
)

;; Aggregated measurements by dekad
(define-map dekad-aggregates
    { location-id: uint, dekad: uint, year: uint }
    {
        mean-vwc: uint,
        sample-count: uint,
        smap-count: uint,
        smos-count: uint,
        insitu-count: uint,
        last-updated: uint
    }
)

;; Historical baseline data
(define-map historical-baselines
    { location-id: uint, dekad: uint }
    {
        baseline-vwc: uint,
        std-deviation: uint,
        years-count: uint
    }
)

;; Read-only functions

(define-read-only (get-oracle-info (oracle principal))
    (map-get? oracles oracle)
)

(define-read-only (get-moisture-reading (location-id uint) (dekad uint) (year uint))
    (map-get? moisture-readings { location-id: location-id, dekad: dekad, year: year })
)

(define-read-only (get-dekad-aggregate (location-id uint) (dekad uint) (year uint))
    (map-get? dekad-aggregates { location-id: location-id, dekad: dekad, year: year })
)

(define-read-only (get-historical-baseline (location-id uint) (dekad uint))
    (map-get? historical-baselines { location-id: location-id, dekad: dekad })
)

(define-read-only (get-oracle-count)
    (var-get oracle-count)
)

(define-read-only (get-reading-count)
    (var-get reading-count)
)

(define-read-only (is-oracle-authorized (oracle principal))
    (match (map-get? oracles oracle)
        oracle-data (get active oracle-data)
        false
    )
)

;; Public functions

;; Register a new oracle
(define-public (register-oracle (oracle principal) (data-source uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (or (is-eq data-source source-smap)
                     (or (is-eq data-source source-smos)
                         (is-eq data-source source-insitu))) err-invalid-source)
        (map-set oracles oracle {
            active: true,
            data-source: data-source,
            submissions: u0,
            last-update: stacks-block-height
        })
        (var-set oracle-count (+ (var-get oracle-count) u1))
        (ok true)
    )
)

;; Deactivate an oracle
(define-public (deactivate-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? oracles oracle)
            oracle-data (begin
                (map-set oracles oracle (merge oracle-data { active: false }))
                (ok true)
            )
            err-no-data
        )
    )
)

;; Submit moisture reading
(define-public (submit-reading 
    (location-id uint)
    (dekad uint)
    (year uint)
    (vwc uint)
    (depth uint)
    (quality uint))
    (let
        (
            (oracle-data (unwrap! (map-get? oracles tx-sender) err-unauthorized-oracle))
        )
        (asserts! (get active oracle-data) err-unauthorized-oracle)
        (asserts! (and (>= vwc u0) (<= vwc u100)) err-invalid-reading)
        (asserts! (and (>= quality quality-good) (<= quality quality-poor)) err-invalid-reading)
        (asserts! (and (>= dekad u1) (<= dekad u36)) err-invalid-reading)
        
        ;; Store the reading
        (map-set moisture-readings
            { location-id: location-id, dekad: dekad, year: year }
            {
                volumetric-water-content: vwc,
                depth-cm: depth,
                quality: quality,
                source: (get data-source oracle-data),
                timestamp: stacks-block-height,
                oracle: tx-sender
            }
        )
        
        ;; Update oracle statistics
        (map-set oracles tx-sender
            (merge oracle-data {
                submissions: (+ (get submissions oracle-data) u1),
                last-update: stacks-block-height
            })
        )
        
        (var-set reading-count (+ (var-get reading-count) u1))
        (ok true)
    )
)

;; Aggregate readings for a dekad
(define-public (aggregate-dekad-data (location-id uint) (dekad uint) (year uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? moisture-readings { location-id: location-id, dekad: dekad, year: year })
            reading-data (begin
                (match (map-get? dekad-aggregates { location-id: location-id, dekad: dekad, year: year })
                    existing-agg (begin
                        ;; Update existing aggregate
                        (let
                            (
                                (new-count (+ (get sample-count existing-agg) u1))
                                (new-mean (/ (+ (* (get mean-vwc existing-agg) (get sample-count existing-agg))
                                               (get volumetric-water-content reading-data))
                                            new-count))
                                (smap-inc (if (is-eq (get source reading-data) source-smap) u1 u0))
                                (smos-inc (if (is-eq (get source reading-data) source-smos) u1 u0))
                                (insitu-inc (if (is-eq (get source reading-data) source-insitu) u1 u0))
                            )
                            (map-set dekad-aggregates
                                { location-id: location-id, dekad: dekad, year: year }
                                {
                                    mean-vwc: new-mean,
                                    sample-count: new-count,
                                    smap-count: (+ (get smap-count existing-agg) smap-inc),
                                    smos-count: (+ (get smos-count existing-agg) smos-inc),
                                    insitu-count: (+ (get insitu-count existing-agg) insitu-inc),
                                    last-updated: stacks-block-height
                                }
                            )
                            (ok true)
                        )
                    )
                    ;; Create new aggregate
                    (begin
                        (map-set dekad-aggregates
                            { location-id: location-id, dekad: dekad, year: year }
                            {
                                mean-vwc: (get volumetric-water-content reading-data),
                                sample-count: u1,
                                smap-count: (if (is-eq (get source reading-data) source-smap) u1 u0),
                                smos-count: (if (is-eq (get source reading-data) source-smos) u1 u0),
                                insitu-count: (if (is-eq (get source reading-data) source-insitu) u1 u0),
                                last-updated: stacks-block-height
                            }
                        )
                        (ok true)
                    )
                )
            )
            err-no-data
        )
    )
)

;; Set historical baseline
(define-public (set-baseline (location-id uint) (dekad uint) (baseline uint) (std-dev uint) (years uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set historical-baselines
            { location-id: location-id, dekad: dekad }
            {
                baseline-vwc: baseline,
                std-deviation: std-dev,
                years-count: years
            }
        )
        (ok true)
    )
)

;; Update minimum quality threshold
(define-public (set-quality-threshold (threshold uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (and (>= threshold quality-good) (<= threshold quality-poor)) err-invalid-reading)
        (var-set min-quality-threshold threshold)
        (ok true)
    )
)


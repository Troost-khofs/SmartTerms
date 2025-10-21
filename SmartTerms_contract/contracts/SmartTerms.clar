;; title: SmartTerms
;; version: 1.0.0
;; summary: Dynamic payment terms protocol with credit scoring and automated discount/penalty application
;; description: This contract manages payment terms for invoices with credit-based discounts and late payment penalties

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-invalid-credit-score (err u104))
(define-constant err-already-paid (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-invalid-terms (err u107))
(define-constant err-payment-not-due (err u108))

;; Credit score tiers (0-1000 scale)
(define-constant tier-excellent u850)
(define-constant tier-good u700)
(define-constant tier-fair u600)

;; Discount rates (basis points: 100 = 1%)
(define-constant discount-excellent u300) ;; 3%
(define-constant discount-good u150)      ;; 1.5%
(define-constant discount-fair u50)       ;; 0.5%

;; Penalty rate per day late (basis points)
(define-constant penalty-rate-per-day u10) ;; 0.1% per day
(define-constant max-penalty-rate u2000)   ;; 20% max penalty

;; Data Variables
(define-data-var invoice-nonce uint u0)

;; Data Maps

;; Customer credit scores
(define-map credit-scores
    principal
    uint
)

;; Invoice details
(define-map invoices
    uint ;; invoice-id
    {
        creditor: principal,
        debtor: principal,
        amount: uint,
        due-date: uint,
        credit-score: uint,
        discount-rate: uint,
        final-amount: uint,
        paid: bool,
        payment-date: (optional uint),
        payment-amount: (optional uint)
    }
)

;; Payment terms configuration
(define-map payment-terms
    principal ;; customer
    {
        payment-period: uint, ;; days
        credit-limit: uint,
        active: bool
    }
)

;; Private Functions

;; Calculate discount based on credit score
(define-private (calculate-discount (credit-score uint))
    (if (>= credit-score tier-excellent)
        discount-excellent
        (if (>= credit-score tier-good)
            discount-good
            (if (>= credit-score tier-fair)
                discount-fair
                u0
            )
        )
    )
)

;; Calculate discounted amount
(define-private (apply-discount (amount uint) (discount-rate uint))
    (let
        (
            (discount (/ (* amount discount-rate) u10000))
        )
        (- amount discount)
    )
)

;; Calculate penalty based on days late
(define-private (calculate-penalty (amount uint) (days-late uint))
    (let
        (
            (penalty-rate (* days-late penalty-rate-per-day))
            (capped-penalty-rate (if (> penalty-rate max-penalty-rate)
                                    max-penalty-rate
                                    penalty-rate))
            (penalty (/ (* amount capped-penalty-rate) u10000))
        )
        penalty
    )
)

;; Public Functions

;; Set or update a customer's credit score (owner only)
(define-public (set-credit-score (customer principal) (score uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= score u1000) err-invalid-credit-score)
        (ok (map-set credit-scores customer score))
    )
)

;; Configure payment terms for a customer (owner only)
(define-public (configure-payment-terms (customer principal) (payment-period uint) (credit-limit uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> payment-period u0) err-invalid-terms)
        (ok (map-set payment-terms customer {
            payment-period: payment-period,
            credit-limit: credit-limit,
            active: true
        }))
    )
)

;; Create a new invoice
(define-public (create-invoice (debtor principal) (amount uint) (payment-period uint))
    (let
        (
            (invoice-id (+ (var-get invoice-nonce) u1))
            (credit-score (default-to u0 (map-get? credit-scores debtor)))
            (discount-rate (calculate-discount credit-score))
            (final-amount (apply-discount amount discount-rate))
            (due-date (+ stacks-block-height payment-period))
        )
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (> payment-period u0) err-invalid-terms)

        (map-set invoices invoice-id {
            creditor: tx-sender,
            debtor: debtor,
            amount: amount,
            due-date: due-date,
            credit-score: credit-score,
            discount-rate: discount-rate,
            final-amount: final-amount,
            paid: false,
            payment-date: none,
            payment-amount: none
        })

        (var-set invoice-nonce invoice-id)
        (ok invoice-id)
    )
)

;; Pay an invoice (with automatic penalty calculation if late)
(define-public (pay-invoice (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
            (debtor (get debtor invoice))
            (final-amount (get final-amount invoice))
            (due-date (get due-date invoice))
            (paid (get paid invoice))
        )
        (asserts! (is-eq tx-sender debtor) err-unauthorized)
        (asserts! (not paid) err-already-paid)

        (let
            (
                (days-late (if (> stacks-block-height due-date)
                              (- stacks-block-height due-date)
                              u0))
                (penalty (if (> days-late u0)
                           (calculate-penalty final-amount days-late)
                           u0))
                (total-amount (+ final-amount penalty))
            )

            ;; Update invoice as paid
            (map-set invoices invoice-id (merge invoice {
                paid: true,
                payment-date: (some stacks-block-height),
                payment-amount: (some total-amount)
            }))

            ;; In a real implementation, this would transfer STX tokens
            ;; For now, we just mark it as paid
            (ok {
                invoice-id: invoice-id,
                amount-paid: total-amount,
                penalty-applied: penalty,
                days-late: days-late
            })
        )
    )
)

;; Mark invoice as paid by creditor (for external payments)
(define-public (mark-invoice-paid (invoice-id uint) (amount-paid uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
            (creditor (get creditor invoice))
            (paid (get paid invoice))
        )
        (asserts! (is-eq tx-sender creditor) err-unauthorized)
        (asserts! (not paid) err-already-paid)

        (ok (map-set invoices invoice-id (merge invoice {
            paid: true,
            payment-date: (some stacks-block-height),
            payment-amount: (some amount-paid)
        })))
    )
)

;; Deactivate payment terms for a customer (owner only)
(define-public (deactivate-payment-terms (customer principal))
    (let
        (
            (terms (unwrap! (map-get? payment-terms customer) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set payment-terms customer (merge terms { active: false })))
    )
)

;; Read-Only Functions

;; Get customer credit score
(define-read-only (get-credit-score (customer principal))
    (ok (default-to u0 (map-get? credit-scores customer)))
)

;; Get invoice details
(define-read-only (get-invoice (invoice-id uint))
    (ok (map-get? invoices invoice-id))
)

;; Get payment terms for a customer
(define-read-only (get-payment-terms (customer principal))
    (ok (map-get? payment-terms customer))
)

;; Calculate what the payment amount would be for an invoice
(define-read-only (calculate-payment-amount (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
            (final-amount (get final-amount invoice))
            (due-date (get due-date invoice))
        )
        (let
            (
                (days-late (if (> stacks-block-height due-date)
                              (- stacks-block-height due-date)
                              u0))
                (penalty (if (> days-late u0)
                           (calculate-penalty final-amount days-late)
                           u0))
                (total-amount (+ final-amount penalty))
            )
            (ok {
                base-amount: (get amount invoice),
                discounted-amount: final-amount,
                penalty: penalty,
                total-amount: total-amount,
                days-late: days-late
            })
        )
    )
)

;; Get discount rate for a given credit score
(define-read-only (get-discount-rate (credit-score uint))
    (ok (calculate-discount credit-score))
)

;; Check if invoice is overdue
(define-read-only (is-invoice-overdue (invoice-id uint))
    (let
        (
            (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
            (due-date (get due-date invoice))
            (paid (get paid invoice))
        )
        (ok (and (> stacks-block-height due-date) (not paid)))
    )
)

;; Get current invoice nonce
(define-read-only (get-invoice-nonce)
    (ok (var-get invoice-nonce))
)

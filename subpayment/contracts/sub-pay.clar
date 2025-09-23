;; Subscription Payment System Smart Contract
;; A professional subscription-based payment system using STX
;; Supports recurring billing, subscription plans, and creator payouts

;; Error constants
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-INSUFFICIENT-FUNDS (err u104))
(define-constant ERR-PLAN-EXISTS (err u105))
(define-constant ERR-SUBSCRIPTION-EXISTS (err u106))
(define-constant ERR-SUBSCRIPTION-EXPIRED (err u107))
(define-constant ERR-SUBSCRIPTION-ACTIVE (err u108))
(define-constant ERR-INVALID-DURATION (err u109))
(define-constant ERR-PLAN-NOT-ACTIVE (err u110))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant PLATFORM-FEE u250) ;; 2.5% platform fee (250 basis points)
(define-constant BASIS-POINTS u10000)
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-EXPIRED "expired")
(define-constant STATUS-CANCELLED "cancelled")

;; Data variables
(define-data-var next-plan-id uint u1)
(define-data-var next-subscription-id uint u1)
(define-data-var platform-balance uint u0)
(define-data-var contract-paused bool false)

;; Subscription plan data structure
(define-map subscription-plans
    { plan-id: uint }
    {
        creator: principal,
        name: (string-ascii 64),
        description: (string-ascii 256),
        price: uint,
        duration: uint, ;; in blocks (approximately 10 minutes per block)
        active: bool,
        subscribers-count: uint,
        created-at: uint,
    }
)

;; Active subscriptions data structure  
(define-map subscriptions
    { subscription-id: uint }
    {
        subscriber: principal,
        plan-id: uint,
        creator: principal,
        started-at: uint,
        expires-at: uint,
        auto-renew: bool,
        total-payments: uint,
        status: (string-ascii 16), ;; "active", "expired", "cancelled"
    }
)

;; User subscription tracking
(define-map user-subscriptions
    {
        subscriber: principal,
        plan-id: uint,
    }
    { subscription-id: uint }
)

;; Creator plans tracking
(define-map creator-plans
    {
        creator: principal,
        plan-id: uint,
    }
    { exists: bool }
)

;; Creator earnings tracking
(define-map creator-earnings
    { creator: principal }
    {
        total-earned: uint,
        available-balance: uint,
        total-withdrawn: uint,
    }
)

;; Platform statistics
(define-map platform-stats
    { key: (string-ascii 32) }
    { value: uint }
)

;; Initialize platform stats
(map-set platform-stats { key: "total-subscriptions" } { value: u0 })
(map-set platform-stats { key: "total-revenue" } { value: u0 })
(map-set platform-stats { key: "active-plans" } { value: u0 })

;; Public functions

;; Create a new subscription plan
(define-public (create-plan
        (name (string-ascii 64))
        (description (string-ascii 256))
        (price uint)
        (duration uint)
    )
    (let (
            (plan-id (var-get next-plan-id))
            (creator tx-sender)
        )
        (asserts! (> price u0) ERR-INVALID-AMOUNT)
        (asserts! (> duration u0) ERR-INVALID-DURATION)
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (> (len name) u0) ERR-INVALID-AMOUNT)
        (asserts! (> (len description) u0) ERR-INVALID-AMOUNT)

        ;; Create the plan
        (map-set subscription-plans { plan-id: plan-id } {
            creator: creator,
            name: name,
            description: description,
            price: price,
            duration: duration,
            active: true,
            subscribers-count: u0,
            created-at: stacks-block-height,
        })

        ;; Track creator plans (validate plan-id first)
        (asserts! (is-eq plan-id (var-get next-plan-id)) ERR-INVALID-AMOUNT)
        (map-set creator-plans {
            creator: creator,
            plan-id: (var-get next-plan-id),
        } { exists: true }
        )

        ;; Initialize creator earnings if first plan
        (if (is-none (map-get? creator-earnings { creator: creator }))
            (map-set creator-earnings { creator: creator } {
                total-earned: u0,
                available-balance: u0,
                total-withdrawn: u0,
            })
            true
        )

        ;; Update platform stats
        (update-platform-stat "active-plans" u1)

        ;; Increment plan ID for next plan
        (var-set next-plan-id (+ plan-id u1))

        (ok plan-id)
    )
)

;; Subscribe to a plan
(define-public (subscribe
        (plan-id uint)
        (auto-renew bool)
    )
    (let (
            (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id })
                ERR-NOT-FOUND
            ))
            (subscriber tx-sender)
            (subscription-id (var-get next-subscription-id))
            (price (get price plan))
            (platform-fee-amount (/ (* price PLATFORM-FEE) BASIS-POINTS))
            (creator-amount (- price platform-fee-amount))
            (expires-at (+ stacks-block-height (get duration plan)))
        )
        (asserts! (get active plan) ERR-PLAN-NOT-ACTIVE)
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts!
            (is-none (map-get? user-subscriptions {
                subscriber: subscriber,
                plan-id: plan-id,
            }))
            ERR-SUBSCRIPTION-EXISTS
        )

        ;; Transfer payment from subscriber
        (try! (stx-transfer? price subscriber (as-contract tx-sender)))

        ;; Create subscription
        (map-set subscriptions { subscription-id: subscription-id } {
            subscriber: subscriber,
            plan-id: plan-id,
            creator: (get creator plan),
            started-at: stacks-block-height,
            expires-at: expires-at,
            auto-renew: auto-renew,
            total-payments: u1,
            status: STATUS-ACTIVE,
        })

        ;; Track user subscription (validate parameters)
        (asserts! (> plan-id u0) ERR-INVALID-AMOUNT)
        (let ((validated-plan-id plan-id))
            (map-set user-subscriptions {
                subscriber: subscriber,
                plan-id: validated-plan-id,
            } { subscription-id: subscription-id }
            )
        )

        ;; Update plan subscriber count
        (map-set subscription-plans { plan-id: plan-id }
            (merge plan { subscribers-count: (+ (get subscribers-count plan) u1) })
        )

        ;; Update creator earnings
        (let ((current-earnings (default-to {
                total-earned: u0,
                available-balance: u0,
                total-withdrawn: u0,
            }
                (map-get? creator-earnings { creator: (get creator plan) })
            )))
            (map-set creator-earnings { creator: (get creator plan) }
                (merge current-earnings {
                    total-earned: (+ (get total-earned current-earnings) creator-amount),
                    available-balance: (+ (get available-balance current-earnings) creator-amount),
                })
            )
        )

        ;; Update platform balance and stats
        (var-set platform-balance
            (+ (var-get platform-balance) platform-fee-amount)
        )
        (update-platform-stat "total-subscriptions" u1)
        (update-platform-stat "total-revenue" price)

        ;; Increment subscription ID
        (var-set next-subscription-id (+ subscription-id u1))

        (ok subscription-id)
    )
)

;; Renew subscription (manual renewal)
(define-public (renew-subscription (subscription-id uint))
    (let (
            (validated-sub-id subscription-id)
            (subscription (unwrap!
                (map-get? subscriptions { subscription-id: validated-sub-id })
                ERR-NOT-FOUND
            ))
            (plan (unwrap!
                (map-get? subscription-plans { plan-id: (get plan-id subscription) })
                ERR-NOT-FOUND
            ))
            (price (get price plan))
            (platform-fee-amount (/ (* price PLATFORM-FEE) BASIS-POINTS))
            (creator-amount (- price platform-fee-amount))
            (new-expires-at (+ stacks-block-height (get duration plan)))
        )
        (asserts! (> subscription-id u0) ERR-INVALID-AMOUNT)
        (asserts! (is-eq tx-sender (get subscriber subscription))
            ERR-UNAUTHORIZED
        )
        (asserts! (get active plan) ERR-PLAN-NOT-ACTIVE)
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts!
            (or
                (is-eq (get status subscription) STATUS-ACTIVE)
                (is-eq (get status subscription) STATUS-EXPIRED)
            )
            ERR-NOT-FOUND
        )

        ;; Transfer renewal payment
        (try! (stx-transfer? price tx-sender (as-contract tx-sender)))

        ;; Update subscription
        (map-set subscriptions { subscription-id: validated-sub-id }
            (merge subscription {
                expires-at: new-expires-at,
                total-payments: (+ (get total-payments subscription) u1),
                status: STATUS-ACTIVE,
            })
        )

        ;; Update creator earnings
        (let ((current-earnings (unwrap!
                (map-get? creator-earnings { creator: (get creator subscription) })
                ERR-NOT-FOUND
            )))
            (map-set creator-earnings { creator: (get creator subscription) }
                (merge current-earnings {
                    total-earned: (+ (get total-earned current-earnings) creator-amount),
                    available-balance: (+ (get available-balance current-earnings) creator-amount),
                })
            )
        )

        ;; Update platform balance and stats
        (var-set platform-balance
            (+ (var-get platform-balance) platform-fee-amount)
        )
        (update-platform-stat "total-revenue" price)

        (ok true)
    )
)

;; Cancel subscription
(define-public (cancel-subscription (subscription-id uint))
    (let (
            (validated-sub-id subscription-id)
            (subscription (unwrap!
                (map-get? subscriptions { subscription-id: validated-sub-id })
                ERR-NOT-FOUND
            ))
            (plan-id (get plan-id subscription))
            (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id })
                ERR-NOT-FOUND
            ))
        )
        (asserts! (> subscription-id u0) ERR-INVALID-AMOUNT)
        (asserts! (is-eq tx-sender (get subscriber subscription))
            ERR-UNAUTHORIZED
        )
        (asserts! (not (is-eq (get status subscription) STATUS-CANCELLED))
            ERR-NOT-FOUND
        )

        ;; Update subscription status
        (map-set subscriptions { subscription-id: validated-sub-id }
            (merge subscription {
                status: STATUS-CANCELLED,
                auto-renew: false,
            })
        )

        ;; Remove from user subscriptions tracking
        (map-delete user-subscriptions {
            subscriber: tx-sender,
            plan-id: plan-id,
        })

        ;; Update plan subscriber count
        (map-set subscription-plans { plan-id: plan-id }
            (merge plan { subscribers-count: (- (get subscribers-count plan) u1) })
        )

        (ok true)
    )
)

;; Creator payout function
(define-public (withdraw-earnings (amount uint))
    (let (
            (creator tx-sender)
            (earnings (unwrap! (map-get? creator-earnings { creator: creator })
                ERR-NOT-FOUND
            ))
        )
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (>= (get available-balance earnings) amount)
            ERR-INSUFFICIENT-FUNDS
        )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)

        ;; Transfer earnings to creator
        (try! (as-contract (stx-transfer? amount tx-sender creator)))

        ;; Update creator earnings
        (map-set creator-earnings { creator: creator }
            (merge earnings {
                available-balance: (- (get available-balance earnings) amount),
                total-withdrawn: (+ (get total-withdrawn earnings) amount),
            })
        )

        (ok true)
    )
)

;; Update subscription plan (creator only)
(define-public (update-plan
        (plan-id uint)
        (name (string-ascii 64))
        (description (string-ascii 256))
        (price uint)
        (active bool)
    )
    (let (
            (validated-plan-id plan-id)
            (plan (unwrap! (map-get? subscription-plans { plan-id: validated-plan-id })
                ERR-NOT-FOUND
            ))
        )
        (asserts! (> plan-id u0) ERR-INVALID-AMOUNT)
        (asserts! (is-eq tx-sender (get creator plan)) ERR-UNAUTHORIZED)
        (asserts! (> price u0) ERR-INVALID-AMOUNT)
        (asserts! (> (len name) u0) ERR-INVALID-AMOUNT)
        (asserts! (> (len description) u0) ERR-INVALID-AMOUNT)

        (map-set subscription-plans { plan-id: validated-plan-id }
            (merge plan {
                name: name,
                description: description,
                price: price,
                active: active,
            })
        )

        (ok true)
    )
)

;; Admin function to pause/unpause contract
(define-public (toggle-contract-pause)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (var-set contract-paused (not (var-get contract-paused)))
        (ok (var-get contract-paused))
    )
)

;; Admin function to withdraw platform fees
(define-public (withdraw-platform-fees (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (>= (var-get platform-balance) amount) ERR-INSUFFICIENT-FUNDS)

        (try! (as-contract (stx-transfer? amount tx-sender CONTRACT-OWNER)))
        (var-set platform-balance (- (var-get platform-balance) amount))

        (ok true)
    )
)

;; Private functions

;; Update platform statistics
(define-private (update-platform-stat
        (key (string-ascii 32))
        (increment uint)
    )
    (let ((current-value (default-to u0 (get value (map-get? platform-stats { key: key })))))
        (map-set platform-stats { key: key } { value: (+ current-value increment) })
    )
)

;; Read-only functions

;; Get subscription plan details
(define-read-only (get-plan (plan-id uint))
    (map-get? subscription-plans { plan-id: plan-id })
)

;; Get subscription details
(define-read-only (get-subscription (subscription-id uint))
    (map-get? subscriptions { subscription-id: subscription-id })
)

;; Get user's subscription for a specific plan
(define-read-only (get-user-subscription
        (subscriber principal)
        (plan-id uint)
    )
    (match (map-get? user-subscriptions {
        subscriber: subscriber,
        plan-id: plan-id,
    })
        subscription-ref (map-get? subscriptions { subscription-id: (get subscription-id subscription-ref) })
        none
    )
)

;; Check if subscription is active
(define-read-only (is-subscription-active (subscription-id uint))
    (match (map-get? subscriptions { subscription-id: subscription-id })
        subscription (and
            (is-eq (get status subscription) STATUS-ACTIVE)
            (> (get expires-at subscription) stacks-block-height)
        )
        false
    )
)

;; Get creator earnings
(define-read-only (get-creator-earnings (creator principal))
    (map-get? creator-earnings { creator: creator })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
    {
        total-subscriptions: (default-to u0
            (get value (map-get? platform-stats { key: "total-subscriptions" }))
        ),
        total-revenue: (default-to u0
            (get value (map-get? platform-stats { key: "total-revenue" }))
        ),
        active-plans: (default-to u0
            (get value (map-get? platform-stats { key: "active-plans" }))
        ),
        platform-balance: (var-get platform-balance),
        contract-paused: (var-get contract-paused),
    }
)

;; Get subscription status for user and plan
(define-read-only (get-subscription-status
        (subscriber principal)
        (plan-id uint)
    )
    (match (get-user-subscription subscriber plan-id)
        subscription
        {
            active: (and (is-eq (get status subscription) STATUS-ACTIVE) (> (get expires-at subscription) stacks-block-height)),
            expires-at: (get expires-at subscription),
            auto-renew: (get auto-renew subscription),
            total-payments: (get total-payments subscription),
        }
        {
            active: false,
            expires-at: u0,
            auto-renew: false,
            total-payments: u0,
        }
    )
)

;; Get current block height (utility function)
(define-read-only (get-block-height)
    stacks-block-height
)

;; Get contract info
(define-read-only (get-contract-info)
    {
        owner: CONTRACT-OWNER,
        platform-fee: PLATFORM-FEE,
        next-plan-id: (var-get next-plan-id),
        next-subscription-id: (var-get next-subscription-id),
        paused: (var-get contract-paused),
    }
)

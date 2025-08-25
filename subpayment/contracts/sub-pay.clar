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

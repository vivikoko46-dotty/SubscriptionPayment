;; Subscription Payment Escrow with Recurring Billing
;; Enables secure recurring payments with subscription management

(define-constant SUBSCRIPTION_ADMIN tx-sender)
(define-constant ERR_ADMIN_ONLY (err u400))
(define-constant ERR_UNAUTHORIZED_SUBSCRIBER (err u401))
(define-constant ERR_SUBSCRIPTION_NOT_FOUND (err u402))
(define-constant ERR_INSUFFICIENT_BALANCE (err u403))
(define-constant ERR_INVALID_AMOUNT (err u404))
(define-constant ERR_SUBSCRIPTION_ACTIVE (err u405))
(define-constant ERR_SUBSCRIPTION_INACTIVE (err u406))
(define-constant ERR_INVALID_BILLING_CYCLE (err u407))
(define-constant ERR_PAYMENT_FAILED (err u408))
(define-constant ERR_SUBSCRIPTION_CANCELLED (err u409))
(define-constant ERR_SUBSCRIPTION_PAUSED (err u410))
(define-constant ERR_SERVICE_SUSPENDED (err u411))
(define-constant ERR_INVALID_DESCRIPTION (err u412))

;; Subscription states
(define-constant SUBSCRIPTION_PENDING u1)
(define-constant SUBSCRIPTION_ACTIVE u2)
(define-constant SUBSCRIPTION_PAUSED u3)
(define-constant SUBSCRIPTION_CANCELLED u4)
(define-constant SUBSCRIPTION_EXPIRED u5)

;; Billing cycle types
(define-constant CYCLE_MONTHLY u1)
(define-constant CYCLE_QUARTERLY u2)
(define-constant CYCLE_ANNUAL u3)

;; Configuration
(define-constant CYCLE_BLOCKS_MONTHLY u4320)
(define-constant CYCLE_BLOCKS_QUARTERLY u12960)
(define-constant CYCLE_BLOCKS_ANNUAL u51840)
(define-constant MAX_SUBSCRIPTION_DURATION u52560)
(define-constant SUBSCRIPTION_FEE_BPS u50)
(define-constant DESC_MAX_LEN u300)

;; Service state
(define-data-var service-suspended bool false)
(define-data-var next-subscription-id uint u1)
(define-data-var total-subscriptions uint u0)
(define-data-var total-subscription-value uint u0)
(define-data-var service-fees-collected uint u0)
(define-data-var fee-rate uint SUBSCRIPTION_FEE_BPS)

;; Subscription structure
(define-map subscriptions
  uint
  {
    subscriber: principal,
    provider: principal,
    payment-amount: uint,
    service-fee: uint,
    description: (string-ascii 300),
    state: uint,
    billing-cycle: uint,
    created-block: uint,
    next-payment-block: uint,
    last-payment-block: (optional uint),
    cancelled-block: (optional uint),
    total-payments: uint,
    failed-payments: uint,
    auto-renew-enabled: bool
  }
)

;; Payment history
(define-map payment-history
  {subscription-id: uint, payment-index: uint}
  {
    payment-amount: uint,
    payment-block: uint,
    payment-status: uint,
    payment-hash: (optional (string-ascii 100))
  }
)

;; Subscriber account
(define-map subscriber-accounts
  principal
  {
    total-subscriptions: uint,
    active-subscriptions: uint,
    total-paid: uint,
    failed-payments-count: uint
  }
)

;; Provider account
(define-map provider-accounts
  principal
  {
    total-subscribers: uint,
    active-subscribers: uint,
    total-received: uint,
    total-refunded: uint
  }
)

;; Security: Check if service is suspended
(define-private (is-service-suspended)
  (var-get service-suspended)
)

;; Security: Verify admin
(define-private (is-admin)
  (is-eq tx-sender SUBSCRIPTION_ADMIN)
)

;; Optimization: Calculate service fee
(define-private (calculate-service-fee (amount uint))
  (/ (* amount (var-get fee-rate)) u10000)
)

;; Optimization: Get cycle duration in blocks
(define-private (get-cycle-duration (cycle-type uint))
  (if (is-eq cycle-type CYCLE_MONTHLY)
    CYCLE_BLOCKS_MONTHLY
    (if (is-eq cycle-type CYCLE_QUARTERLY)
      CYCLE_BLOCKS_QUARTERLY
      CYCLE_BLOCKS_ANNUAL
    )
  )
)

;; Enhanced validation: Subscription parameters
(define-private (validate-subscription-params
  (payment-amount uint)
  (description (string-ascii 300))
  (billing-cycle uint)
)
  (and
    (> payment-amount u0)
    (<= payment-amount u1000000000000)
    (>= (len description) u5)
    (<= (len description) DESC_MAX_LEN)
    (or (is-eq billing-cycle CYCLE_MONTHLY)
        (or (is-eq billing-cycle CYCLE_QUARTERLY)
            (is-eq billing-cycle CYCLE_ANNUAL)))
  )
)

;; Public: Create subscription
(define-public (create-subscription
  (provider principal)
  (payment-amount uint)
  (description (string-ascii 300))
  (billing-cycle uint)
  (auto-renew-enabled bool)
)
  (let (
    (subscription-id (var-get next-subscription-id))
    (service-fee (calculate-service-fee payment-amount))
    (cycle-duration (get-cycle-duration billing-cycle))
  )
    (begin
      (asserts! (not (is-service-suspended)) ERR_SERVICE_SUSPENDED)
      (asserts! (validate-subscription-params payment-amount description billing-cycle) ERR_INVALID_AMOUNT)
      (asserts! (not (is-eq tx-sender provider)) ERR_UNAUTHORIZED_SUBSCRIBER)
      
      (map-set subscriptions subscription-id {
        subscriber: tx-sender,
        provider: provider,
        payment-amount: payment-amount,
        service-fee: service-fee,
        description: description,
        state: SUBSCRIPTION_PENDING,
        billing-cycle: billing-cycle,
        created-block: stacks-block-height,
        next-payment-block: (+ stacks-block-height cycle-duration),
        last-payment-block: none,
        cancelled-block: none,
        total-payments: u0,
        failed-payments: u0,
        auto-renew-enabled: auto-renew-enabled
      })
      
      (var-set next-subscription-id (+ subscription-id u1))
      (var-set total-subscriptions (+ (var-get total-subscriptions) u1))
      
      (print {
        action: "create-subscription",
        subscription-id: subscription-id,
        subscriber: tx-sender,
        provider: provider,
        payment-amount: payment-amount,
        billing-cycle: billing-cycle
      })
      
      (ok subscription-id)
    )
  )
)

;; Public: Activate subscription
(define-public (activate-subscription (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions subscription-id) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (begin
      (asserts! (not (is-service-suspended)) ERR_SERVICE_SUSPENDED)
      (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_UNAUTHORIZED_SUBSCRIBER)
      (asserts! (is-eq (get state subscription) SUBSCRIPTION_PENDING) ERR_SUBSCRIPTION_ACTIVE)
      
      (map-set subscriptions subscription-id 
        (merge subscription {state: SUBSCRIPTION_ACTIVE}))
      
      (print {
        action: "activate-subscription",
        subscription-id: subscription-id
      })
      
      (ok true)
    )
  )
)

;; Public: Process subscription payment
(define-public (process-subscription-payment (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions subscription-id) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (begin
      (asserts! (not (is-service-suspended)) ERR_SERVICE_SUSPENDED)
      (asserts! (is-eq (get state subscription) SUBSCRIPTION_ACTIVE) ERR_SUBSCRIPTION_INACTIVE)
      (asserts! (>= stacks-block-height (get next-payment-block subscription)) ERR_SUBSCRIPTION_INACTIVE)
      
      (let (
        (total-amount (+ (get payment-amount subscription) (get service-fee subscription)))
        (cycle-duration (get-cycle-duration (get billing-cycle subscription)))
      )
        (try! (stx-transfer? total-amount (get subscriber subscription) (as-contract tx-sender)))
        
        (map-set subscriptions subscription-id 
          (merge subscription {
            last-payment-block: (some stacks-block-height),
            next-payment-block: (+ stacks-block-height cycle-duration),
            total-payments: (+ (get total-payments subscription) u1)
          }))
        
        (try! (as-contract (stx-transfer? (get payment-amount subscription) tx-sender (get provider subscription))))
        (try! (as-contract (stx-transfer? (get service-fee subscription) tx-sender SUBSCRIPTION_ADMIN)))
        (var-set service-fees-collected (+ (var-get service-fees-collected) (get service-fee subscription)))
        
        (var-set total-subscription-value (+ (var-get total-subscription-value) (get payment-amount subscription)))
        
        (print {
          action: "process-subscription-payment",
          subscription-id: subscription-id,
          payment-amount: (get payment-amount subscription)
        })
        
        (ok true)
      )
    )
  )
)

;; Public: Pause subscription
(define-public (pause-subscription (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions subscription-id) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (begin
      (asserts! (not (is-service-suspended)) ERR_SERVICE_SUSPENDED)
      (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_UNAUTHORIZED_SUBSCRIBER)
      (asserts! (is-eq (get state subscription) SUBSCRIPTION_ACTIVE) ERR_SUBSCRIPTION_INACTIVE)
      
      (map-set subscriptions subscription-id 
        (merge subscription {state: SUBSCRIPTION_PAUSED}))
      
      (print {
        action: "pause-subscription",
        subscription-id: subscription-id
      })
      
      (ok true)
    )
  )
)

;; Public: Resume subscription
(define-public (resume-subscription (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions subscription-id) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (begin
      (asserts! (not (is-service-suspended)) ERR_SERVICE_SUSPENDED)
      (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_UNAUTHORIZED_SUBSCRIBER)
      (asserts! (is-eq (get state subscription) SUBSCRIPTION_PAUSED) ERR_SUBSCRIPTION_INACTIVE)
      
      (map-set subscriptions subscription-id 
        (merge subscription {state: SUBSCRIPTION_ACTIVE}))
      
      (print {
        action: "resume-subscription",
        subscription-id: subscription-id
      })
      
      (ok true)
    )
  )
)

;; Public: Cancel subscription
(define-public (cancel-subscription (subscription-id uint))
  (let (
    (subscription (unwrap! (map-get? subscriptions subscription-id) ERR_SUBSCRIPTION_NOT_FOUND))
  )
    (begin
      (asserts! (not (is-service-suspended)) ERR_SERVICE_SUSPENDED)
      (asserts! (is-eq tx-sender (get subscriber subscription)) ERR_UNAUTHORIZED_SUBSCRIBER)
      (asserts! (not (is-eq (get state subscription) SUBSCRIPTION_CANCELLED)) ERR_SUBSCRIPTION_CANCELLED)
      
      (map-set subscriptions subscription-id 
        (merge subscription {
          state: SUBSCRIPTION_CANCELLED,
          cancelled-block: (some stacks-block-height)
        }))
      
      (print {
        action: "cancel-subscription",
        subscription-id: subscription-id
      })
      
      (ok true)
    )
  )
)

;; Admin: Suspend service
(define-public (suspend-service)
  (begin
    (asserts! (is-admin) ERR_ADMIN_ONLY)
    (var-set service-suspended true)
    (print {action: "suspend-service"})
    (ok true)
  )
)

;; Admin: Resume service
(define-public (resume-service)
  (begin
    (asserts! (is-admin) ERR_ADMIN_ONLY)
    (var-set service-suspended false)
    (print {action: "resume-service"})
    (ok true)
  )
)

;; Read-only: Get subscription
(define-read-only (get-subscription (subscription-id uint))
  (map-get? subscriptions subscription-id)
)

;; Read-only: Get payment history
(define-read-only (get-payment-history (subscription-id uint) (payment-index uint))
  (map-get? payment-history {subscription-id: subscription-id, payment-index: payment-index})
)

;; Read-only: Get service stats
(define-read-only (get-service-stats)
  {
    total-subscriptions: (var-get total-subscriptions),
    total-subscription-value: (var-get total-subscription-value),
    service-fees: (var-get service-fees-collected),
    is-suspended: (is-service-suspended)
  }
)


;; title: LandDeal
;; version: 1.0.0
;; summary: Escrow system for raw land purchase transactions
;; description: A secure escrow smart contract that protects both buyers and sellers
;;              in raw land transactions by holding funds until conditions are met

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-DEAL-NOT-FOUND (err u101))
(define-constant ERR-DEAL-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u103))
(define-constant ERR-DEAL-NOT-PENDING (err u104))
(define-constant ERR-DEAL-EXPIRED (err u105))
(define-constant ERR-INVALID-PARTICIPANT (err u106))
(define-constant ERR-FUNDS-ALREADY-DEPOSITED (err u107))
(define-constant ERR-NO-FUNDS-TO-WITHDRAW (err u108))

;; Deal status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-FUNDED u1)
(define-constant STATUS-COMPLETED u2)
(define-constant STATUS-CANCELLED u3)
(define-constant STATUS-DISPUTED u4)

;; data maps
(define-map deals
  { deal-id: uint }
  {
    seller: principal,
    buyer: principal,
    land-description: (string-ascii 500),
    purchase-price: uint,
    escrow-amount: uint,
    deposit-deadline: uint,
    closing-deadline: uint,
    status: uint,
    seller-approved: bool,
    buyer-approved: bool,
    arbitrator: (optional principal),
    created-at: uint
  }
)

(define-map deal-funds
  { deal-id: uint }
  { amount: uint }
)

;; data vars
(define-data-var next-deal-id uint u1)
(define-data-var contract-fee-rate uint u250) ;; 2.5% fee (250 basis points)

;; private functions
(define-private (is-deal-participant (deal-id uint) (user principal))
  (match (map-get? deals { deal-id: deal-id })
    deal-data
      (or (is-eq user (get seller deal-data))
          (is-eq user (get buyer deal-data))
          (match (get arbitrator deal-data)
            arbitrator-principal (is-eq user arbitrator-principal)
            false))
    false
  )
)

(define-private (calculate-contract-fee (amount uint))
  (/ (* amount (var-get contract-fee-rate)) u10000)
)

;; read only functions
(define-read-only (get-deal (deal-id uint))
  (map-get? deals { deal-id: deal-id })
)

(define-read-only (get-deal-funds (deal-id uint))
  (map-get? deal-funds { deal-id: deal-id })
)

(define-read-only (get-next-deal-id)
  (var-get next-deal-id)
)

(define-read-only (get-contract-fee-rate)
  (var-get contract-fee-rate)
)

(define-read-only (is-deal-expired (deal-id uint))
  (match (map-get? deals { deal-id: deal-id })
    deal-data
      (let ((current-height block-height)
            (status (get status deal-data)))
        (and (is-eq status STATUS-PENDING)
             (> current-height (get deposit-deadline deal-data))))
    false
  )
)

;; public functions

;; Create a new land deal
(define-public (create-deal
    (seller principal)
    (buyer principal)
    (land-description (string-ascii 500))
    (purchase-price uint)
    (escrow-amount uint)
    (deposit-deadline uint)
    (closing-deadline uint)
    (arbitrator (optional principal)))
  (let ((deal-id (var-get next-deal-id)))
    (asserts! (> purchase-price u0) ERR-INSUFFICIENT-PAYMENT)
    (asserts! (> escrow-amount u0) ERR-INSUFFICIENT-PAYMENT)
    (asserts! (> deposit-deadline block-height) ERR-DEAL-EXPIRED)
    (asserts! (> closing-deadline deposit-deadline) ERR-DEAL-EXPIRED)
    (asserts! (not (is-eq seller buyer)) ERR-INVALID-PARTICIPANT)

    (map-set deals
      { deal-id: deal-id }
      {
        seller: seller,
        buyer: buyer,
        land-description: land-description,
        purchase-price: purchase-price,
        escrow-amount: escrow-amount,
        deposit-deadline: deposit-deadline,
        closing-deadline: closing-deadline,
        status: STATUS-PENDING,
        seller-approved: false,
        buyer-approved: false,
        arbitrator: arbitrator,
        created-at: block-height
      }
    )

    (var-set next-deal-id (+ deal-id u1))
    (ok deal-id)
  )
)

;; Deposit escrow funds (buyer calls this)
(define-public (deposit-escrow (deal-id uint))
  (let ((deal-data (unwrap! (map-get? deals { deal-id: deal-id }) ERR-DEAL-NOT-FOUND))
        (existing-funds (default-to { amount: u0 } (map-get? deal-funds { deal-id: deal-id }))))

    (asserts! (is-eq tx-sender (get buyer deal-data)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status deal-data) STATUS-PENDING) ERR-DEAL-NOT-PENDING)
    (asserts! (<= block-height (get deposit-deadline deal-data)) ERR-DEAL-EXPIRED)
    (asserts! (is-eq (get amount existing-funds) u0) ERR-FUNDS-ALREADY-DEPOSITED)

    ;; Transfer STX from buyer to contract
    (try! (stx-transfer? (get escrow-amount deal-data) tx-sender (as-contract tx-sender)))

    ;; Record the deposited funds
    (map-set deal-funds
      { deal-id: deal-id }
      { amount: (get escrow-amount deal-data) }
    )

    ;; Update deal status to funded
    (map-set deals
      { deal-id: deal-id }
      (merge deal-data { status: STATUS-FUNDED })
    )

    (ok true)
  )
)

;; Approve deal completion (both parties must approve)
(define-public (approve-completion (deal-id uint))
  (let ((deal-data (unwrap! (map-get? deals { deal-id: deal-id }) ERR-DEAL-NOT-FOUND)))

    (asserts! (is-deal-participant deal-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status deal-data) STATUS-FUNDED) ERR-DEAL-NOT-PENDING)
    (asserts! (<= block-height (get closing-deadline deal-data)) ERR-DEAL-EXPIRED)

    (let ((updated-deal
            (if (is-eq tx-sender (get seller deal-data))
                (merge deal-data { seller-approved: true })
                (if (is-eq tx-sender (get buyer deal-data))
                    (merge deal-data { buyer-approved: true })
                    deal-data))))

      (map-set deals { deal-id: deal-id } updated-deal)

      ;; If both parties approved, complete the deal
      (if (and (get seller-approved updated-deal) (get buyer-approved updated-deal))
          (complete-deal deal-id)
          (ok true))
    )
  )
)

;; Complete the deal and release funds to seller
(define-private (complete-deal (deal-id uint))
  (let ((deal-data (unwrap! (map-get? deals { deal-id: deal-id }) ERR-DEAL-NOT-FOUND))
        (funds-data (unwrap! (map-get? deal-funds { deal-id: deal-id }) ERR-NO-FUNDS-TO-WITHDRAW)))

    (let ((escrow-amount (get amount funds-data))
          (contract-fee (calculate-contract-fee escrow-amount))
          (seller-amount (- escrow-amount contract-fee)))

      ;; Transfer funds to seller (minus contract fee)
      (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller deal-data))))

      ;; Transfer contract fee to contract owner
      (try! (as-contract (stx-transfer? contract-fee tx-sender CONTRACT-OWNER)))

      ;; Update deal status to completed
      (map-set deals
        { deal-id: deal-id }
        (merge deal-data { status: STATUS-COMPLETED })
      )

      ;; Clear the funds record
      (map-delete deal-funds { deal-id: deal-id })

      (ok true)
    )
  )
)

;; Cancel deal (only if not yet funded or if expired)
(define-public (cancel-deal (deal-id uint))
  (let ((deal-data (unwrap! (map-get? deals { deal-id: deal-id }) ERR-DEAL-NOT-FOUND))
        (funds-data (map-get? deal-funds { deal-id: deal-id })))

    (asserts! (is-deal-participant deal-id tx-sender) ERR-UNAUTHORIZED)

    (let ((is-expired (> block-height (get closing-deadline deal-data)))
          (is-pending (is-eq (get status deal-data) STATUS-PENDING))
          (is-funded (is-eq (get status deal-data) STATUS-FUNDED)))

      ;; Can cancel if pending or if funded but expired
      (asserts! (or is-pending (and is-funded is-expired)) ERR-DEAL-NOT-PENDING)

      ;; If there are funds deposited, return them to buyer
      (match funds-data
        funds
          (begin
            (try! (as-contract (stx-transfer? (get amount funds) tx-sender (get buyer deal-data))))
            (map-delete deal-funds { deal-id: deal-id }))
        true)

      ;; Update deal status to cancelled
      (map-set deals
        { deal-id: deal-id }
        (merge deal-data { status: STATUS-CANCELLED })
      )

      (ok true)
    )
  )
)

;; Initiate dispute (for arbitrator to resolve)
(define-public (initiate-dispute (deal-id uint))
  (let ((deal-data (unwrap! (map-get? deals { deal-id: deal-id }) ERR-DEAL-NOT-FOUND)))

    (asserts! (is-deal-participant deal-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status deal-data) STATUS-FUNDED) ERR-DEAL-NOT-PENDING)

    ;; Update deal status to disputed
    (map-set deals
      { deal-id: deal-id }
      (merge deal-data { status: STATUS-DISPUTED })
    )

    (ok true)
  )
)

;; Resolve dispute (only arbitrator can call this)
(define-public (resolve-dispute (deal-id uint) (award-to-seller bool))
  (let ((deal-data (unwrap! (map-get? deals { deal-id: deal-id }) ERR-DEAL-NOT-FOUND))
        (funds-data (unwrap! (map-get? deal-funds { deal-id: deal-id }) ERR-NO-FUNDS-TO-WITHDRAW)))

    ;; Only arbitrator can resolve disputes
    (match (get arbitrator deal-data)
      arbitrator-principal
        (asserts! (is-eq tx-sender arbitrator-principal) ERR-UNAUTHORIZED)
      (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED))

    (asserts! (is-eq (get status deal-data) STATUS-DISPUTED) ERR-DEAL-NOT-PENDING)

    (let ((escrow-amount (get amount funds-data))
          (contract-fee (calculate-contract-fee escrow-amount))
          (net-amount (- escrow-amount contract-fee))
          (recipient (if award-to-seller (get seller deal-data) (get buyer deal-data))))

      ;; Transfer funds to determined recipient
      (try! (as-contract (stx-transfer? net-amount tx-sender recipient)))

      ;; Transfer contract fee to contract owner
      (try! (as-contract (stx-transfer? contract-fee tx-sender CONTRACT-OWNER)))

      ;; Update deal status to completed
      (map-set deals
        { deal-id: deal-id }
        (merge deal-data { status: STATUS-COMPLETED })
      )

      ;; Clear the funds record
      (map-delete deal-funds { deal-id: deal-id })

      (ok true)
    )
  )
)

;; Update contract fee rate (only contract owner)
(define-public (set-contract-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= new-rate u1000) ERR-INSUFFICIENT-PAYMENT) ;; Max 10% fee
    (var-set contract-fee-rate new-rate)
    (ok true)
  )
)

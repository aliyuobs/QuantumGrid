;; QuantumGrid: Distributed Computing Infrastructure Protocol
;; A decentralized platform for tokenizing and trading computational resources
;; across quantum-enabled computing networks

;; Error constants with descriptive codes
(define-constant ERR_INSUFFICIENT_PERMISSIONS (err u1001))
(define-constant ERR_RESOURCE_NOT_FOUND (err u1002))
(define-constant ERR_INSUFFICIENT_BALANCE (err u1003))
(define-constant ERR_INVALID_PARAMETERS (err u1004))
(define-constant ERR_RESOURCE_INACTIVE (err u1005))
(define-constant ERR_TRANSFER_TO_SELF (err u1006))

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_RESOURCE_TYPE_LENGTH u128)
(define-constant MIN_PROCESSING_CAPACITY u1)

;; Data structures for quantum computing resources
(define-map quantum-nodes
  { node-id: uint }
  {
    node-operator: principal,
    compute-type: (string-utf8 128),
    processing-capacity: uint,
    quantum-efficiency: uint,
    network-latency: uint,
    operational-status: bool,
    registration-timestamp: uint,
    last-activity: uint
  }
)

;; Token balances for computational power units
(define-map computational-balances
  { holder: principal, node-id: uint }
  { compute-units: uint }
)

;; Node performance metrics
(define-map performance-metrics
  { node-id: uint }
  {
    total-tasks-completed: uint,
    average-completion-time: uint,
    reliability-score: uint,
    uptime-percentage: uint
  }
)

;; Authorized operators for emergency functions
(define-map authorized-operators
  { operator: principal }
  { authorized: bool }
)

;; Global state variables
(define-data-var total-node-count uint u0)
(define-data-var total-compute-units uint u0)
(define-data-var protocol-fee-rate uint u25) ;; 0.25% in basis points

;; Events for off-chain indexing
(define-data-var last-event-id uint u0)

;; Read-only functions for querying network state
(define-read-only (get-quantum-node (node-id uint))
  (map-get? quantum-nodes { node-id: node-id })
)

(define-read-only (get-computational-balance (holder principal) (node-id uint))
  (default-to
    { compute-units: u0 }
    (map-get? computational-balances { holder: holder, node-id: node-id })
  )
)

(define-read-only (get-node-performance (node-id uint))
  (map-get? performance-metrics { node-id: node-id })
)

(define-read-only (get-total-network-nodes)
  (var-get total-node-count)
)

(define-read-only (get-total-compute-power)
  (var-get total-compute-units)
)

(define-read-only (get-protocol-fee-rate)
  (var-get protocol-fee-rate)
)

(define-read-only (is-authorized-operator (operator principal))
  (default-to false (get authorized (map-get? authorized-operators { operator: operator })))
)

(define-read-only (calculate-network-hash (node-id uint) (capacity uint))
  (+ (* node-id u7919) (* capacity u31))
)

;; Public functions for network operations

;; Register a new quantum computing node
(define-public (register-quantum-node
    (compute-type (string-utf8 128))
    (processing-capacity uint)
    (quantum-efficiency uint)
    (network-latency uint))
  (let ((new-node-id (+ (var-get total-node-count) u1))
        (current-block block-height))
    
    ;; Input validation
    (asserts! (> (len compute-type) u0) ERR_INVALID_PARAMETERS)
    (asserts! (<= (len compute-type) MAX_RESOURCE_TYPE_LENGTH) ERR_INVALID_PARAMETERS)
    (asserts! (>= processing-capacity MIN_PROCESSING_CAPACITY) ERR_INVALID_PARAMETERS)
    (asserts! (> quantum-efficiency u0) ERR_INVALID_PARAMETERS)
    
    ;; Register the quantum node
    (map-set quantum-nodes
      { node-id: new-node-id }
      {
        node-operator: tx-sender,
        compute-type: compute-type,
        processing-capacity: processing-capacity,
        quantum-efficiency: quantum-efficiency,
        network-latency: network-latency,
        operational-status: true,
        registration-timestamp: current-block,
        last-activity: current-block
      }
    )
    
    ;; Initialize performance metrics
    (map-set performance-metrics
      { node-id: new-node-id }
      {
        total-tasks-completed: u0,
        average-completion-time: u0,
        reliability-score: u100,
        uptime-percentage: u100
      }
    )
    
    ;; Update global counters
    (var-set total-node-count new-node-id)
    (var-set total-compute-units (+ (var-get total-compute-units) processing-capacity))
    
    (ok new-node-id)
  )
)

;; Mint computational tokens for node operators
(define-public (mint-compute-tokens (node-id uint) (compute-units uint))
  (let ((quantum-node (unwrap! (get-quantum-node node-id) ERR_RESOURCE_NOT_FOUND))
        (current-balance (get compute-units (get-computational-balance tx-sender node-id))))
    
    ;; Verify permissions
    (asserts! (is-eq tx-sender (get node-operator quantum-node)) ERR_INSUFFICIENT_PERMISSIONS)
    (asserts! (get operational-status quantum-node) ERR_RESOURCE_INACTIVE)
    (asserts! (> compute-units u0) ERR_INVALID_PARAMETERS)
    
    ;; Mint tokens
    (map-set computational-balances
      { holder: tx-sender, node-id: node-id }
      { compute-units: (+ current-balance compute-units) }
    )
    
    ;; Update node activity
    (map-set quantum-nodes
      { node-id: node-id }
      (merge quantum-node { last-activity: block-height })
    )
    
    (ok true)
  )
)

;; Transfer computational tokens between addresses
(define-public (transfer-compute-power 
    (node-id uint) 
    (compute-units uint) 
    (recipient principal))
  (let ((sender-balance (get compute-units (get-computational-balance tx-sender node-id)))
        (recipient-balance (get compute-units (get-computational-balance recipient node-id)))
        (protocol-fee (/ (* compute-units (var-get protocol-fee-rate)) u10000)))
    
    ;; Input validation
    (asserts! (not (is-eq tx-sender recipient)) ERR_TRANSFER_TO_SELF)
    (asserts! (> compute-units u0) ERR_INVALID_PARAMETERS)
    (asserts! (>= sender-balance (+ compute-units protocol-fee)) ERR_INSUFFICIENT_BALANCE)
    
    ;; Execute transfer with fee
    (map-set computational-balances
      { holder: tx-sender, node-id: node-id }
      { compute-units: (- sender-balance (+ compute-units protocol-fee)) }
    )
    
    (map-set computational-balances
      { holder: recipient, node-id: node-id }
      { compute-units: (+ recipient-balance compute-units) }
    )
    
    ;; Handle protocol fee (burned or sent to treasury)
    (if (> protocol-fee u0)
      (map-set computational-balances
        { holder: CONTRACT_OWNER, node-id: node-id }
        { compute-units: (+ (get compute-units (get-computational-balance CONTRACT_OWNER node-id)) protocol-fee) }
      )
      true
    )
    
    (ok true)
  )
)

;; Update node performance metrics
(define-public (update-performance-metrics
    (node-id uint)
    (tasks-completed uint)
    (avg-completion-time uint)
    (reliability-score uint)
    (uptime-percentage uint))
  (let ((quantum-node (unwrap! (get-quantum-node node-id) ERR_RESOURCE_NOT_FOUND)))
    
    ;; Verify permissions
    (asserts! (is-eq tx-sender (get node-operator quantum-node)) ERR_INSUFFICIENT_PERMISSIONS)
    (asserts! (<= reliability-score u100) ERR_INVALID_PARAMETERS)
    (asserts! (<= uptime-percentage u100) ERR_INVALID_PARAMETERS)
    
    ;; Update metrics
    (map-set performance-metrics
      { node-id: node-id }
      {
        total-tasks-completed: tasks-completed,
        average-completion-time: avg-completion-time,
        reliability-score: reliability-score,
        uptime-percentage: uptime-percentage
      }
    )
    
    (ok true)
  )
)

;; Toggle node operational status
(define-public (toggle-node-status (node-id uint))
  (let ((quantum-node (unwrap! (get-quantum-node node-id) ERR_RESOURCE_NOT_FOUND)))
    
    ;; Verify permissions
    (asserts! (is-eq tx-sender (get node-operator quantum-node)) ERR_INSUFFICIENT_PERMISSIONS)
    
    ;; Toggle status
    (map-set quantum-nodes
      { node-id: node-id }
      (merge quantum-node { 
        operational-status: (not (get operational-status quantum-node)),
        last-activity: block-height
      })
    )
    
    (ok (not (get operational-status quantum-node)))
  )
)

;; Administrative functions

;; Update protocol fee (only contract owner)
(define-public (set-protocol-fee (new-fee-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_INSUFFICIENT_PERMISSIONS)
    (asserts! (<= new-fee-rate u1000) ERR_INVALID_PARAMETERS) ;; Max 10%
    (var-set protocol-fee-rate new-fee-rate)
    (ok true)
  )
)

;; Authorize emergency operators
(define-public (authorize-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_INSUFFICIENT_PERMISSIONS)
    (map-set authorized-operators { operator: operator } { authorized: true })
    (ok true)
  )
)

;; Emergency pause function for authorized operators
(define-public (emergency-pause-node (node-id uint))
  (let ((quantum-node (unwrap! (get-quantum-node node-id) ERR_RESOURCE_NOT_FOUND)))
    
    (asserts! (or 
      (is-eq tx-sender CONTRACT_OWNER)
      (is-authorized-operator tx-sender)
    ) ERR_INSUFFICIENT_PERMISSIONS)
    
    (map-set quantum-nodes
      { node-id: node-id }
      (merge quantum-node { operational-status: false })
    )
    
    (ok true)
  )
)
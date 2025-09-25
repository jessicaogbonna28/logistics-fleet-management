;; Fleet Optimizer Contract
;; Track vehicle locations, manage fuel costs, and automate driver compensation based on deliveries

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_VEHICLE_NOT_FOUND (err u101))
(define-constant ERR_DRIVER_NOT_FOUND (err u102))
(define-constant ERR_ROUTE_NOT_FOUND (err u103))
(define-constant ERR_INVALID_STATUS (err u104))
(define-constant ERR_INSUFFICIENT_FUNDS (err u105))
(define-constant ERR_INVALID_PAYMENT (err u106))
(define-constant ERR_ROUTE_IN_PROGRESS (err u107))
(define-constant ERR_VEHICLE_UNAVAILABLE (err u108))
(define-constant ERR_INVALID_COORDINATES (err u109))

;; Status constants
(define-constant STATUS_IDLE u0)
(define-constant STATUS_IN_TRANSIT u1)
(define-constant STATUS_DELIVERED u2)
(define-constant STATUS_MAINTENANCE u3)
(define-constant STATUS_CANCELLED u4)

;; Vehicle type constants
(define-constant VEHICLE_TRUCK u0)
(define-constant VEHICLE_VAN u1)
(define-constant VEHICLE_CAR u2)
(define-constant VEHICLE_MOTORCYCLE u3)

;; Data Variables
(define-data-var next-vehicle-id uint u1)
(define-data-var next-driver-id uint u1)
(define-data-var next-route-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var total-vehicles uint u0)
(define-data-var total-drivers uint u0)
(define-data-var total-fuel-costs uint u0)
(define-data-var total-payments-made uint u0)
(define-data-var contract-balance uint u0)

;; Data Maps
(define-map vehicles
  { vehicle-id: uint }
  {
    vehicle-number: (string-ascii 50),
    vehicle-type: uint,
    make-model: (string-ascii 100),
    year: uint,
    owner: principal,
    current-driver: (optional principal),
    capacity-kg: uint,
    fuel-efficiency: uint,
    status: uint,
    current-latitude: int,
    current-longitude: int,
    last-maintenance: uint,
    total-mileage: uint,
    registration-date: uint
  }
)

(define-map drivers
  { driver-id: uint }
  {
    driver-address: principal,
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    phone: (string-ascii 20),
    rating: uint,
    total-deliveries: uint,
    total-earnings: uint,
    current-vehicle: (optional uint),
    active: bool,
    registration-date: uint,
    last-activity: uint
  }
)

(define-map routes
  { route-id: uint }
  {
    vehicle-id: uint,
    driver-id: uint,
    origin-address: (string-ascii 200),
    destination-address: (string-ascii 200),
    origin-lat: int,
    origin-lng: int,
    dest-lat: int,
    dest-lng: int,
    estimated-distance: uint,
    estimated-duration: uint,
    actual-distance: (optional uint),
    actual-duration: (optional uint),
    cargo-weight: uint,
    status: uint,
    created-at: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    fuel-cost: uint,
    base-payment: uint
  }
)

(define-map fuel-records
  { vehicle-id: uint, record-id: uint }
  {
    fuel-amount: uint,
    fuel-cost: uint,
    fuel-station: (string-ascii 200),
    odometer-reading: uint,
    timestamp: uint,
    driver-id: uint,
    route-id: (optional uint)
  }
)

(define-map driver-payments
  { payment-id: uint }
  {
    driver-id: uint,
    route-id: uint,
    base-payment: uint,
    fuel-reimbursement: uint,
    performance-bonus: uint,
    total-amount: uint,
    payment-date: uint,
    processed: bool
  }
)

(define-map vehicle-maintenance
  { vehicle-id: uint, maintenance-id: uint }
  {
    maintenance-type: (string-ascii 100),
    description: (string-ascii 500),
    cost: uint,
    performed-by: (string-ascii 100),
    date-performed: uint,
    next-scheduled: uint,
    odometer-reading: uint
  }
)

(define-map delivery-confirmations
  { route-id: uint }
  {
    customer-signature: (string-ascii 128),
    delivery-photo-hash: (string-ascii 64),
    delivery-notes: (string-ascii 300),
    confirmed-by: principal,
    confirmation-time: uint,
    customer-rating: uint
  }
)

;; Public Functions

;; Register a new vehicle in the fleet
(define-public (register-vehicle
    (vehicle-number (string-ascii 50))
    (vehicle-type uint)
    (make-model (string-ascii 100))
    (year uint)
    (owner principal)
    (capacity-kg uint)
    (fuel-efficiency uint))
  (let
    (
      (vehicle-id (var-get next-vehicle-id))
    )
    (map-set vehicles
      { vehicle-id: vehicle-id }
      {
        vehicle-number: vehicle-number,
        vehicle-type: vehicle-type,
        make-model: make-model,
        year: year,
        owner: owner,
        current-driver: none,
        capacity-kg: capacity-kg,
        fuel-efficiency: fuel-efficiency,
        status: STATUS_IDLE,
        current-latitude: 0,
        current-longitude: 0,
        last-maintenance: block-height,
        total-mileage: u0,
        registration-date: block-height
      }
    )
    (var-set next-vehicle-id (+ vehicle-id u1))
    (var-set total-vehicles (+ (var-get total-vehicles) u1))
    (ok vehicle-id)
  )
)

;; Register a new driver
(define-public (register-driver
    (name (string-ascii 100))
    (license-number (string-ascii 50))
    (phone (string-ascii 20)))
  (let
    (
      (driver-id (var-get next-driver-id))
    )
    (map-set drivers
      { driver-id: driver-id }
      {
        driver-address: tx-sender,
        name: name,
        license-number: license-number,
        phone: phone,
        rating: u5,
        total-deliveries: u0,
        total-earnings: u0,
        current-vehicle: none,
        active: true,
        registration-date: block-height,
        last-activity: block-height
      }
    )
    (var-set next-driver-id (+ driver-id u1))
    (var-set total-drivers (+ (var-get total-drivers) u1))
    (ok driver-id)
  )
)

;; Assign driver to vehicle
(define-public (assign-driver-to-vehicle (driver-id uint) (vehicle-id uint))
  (let
    (
      (vehicle-data (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR_VEHICLE_NOT_FOUND))
      (driver-data (unwrap! (map-get? drivers { driver-id: driver-id }) ERR_DRIVER_NOT_FOUND))
    )
    (asserts! (is-eq (get owner vehicle-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status vehicle-data) STATUS_IDLE) ERR_VEHICLE_UNAVAILABLE)
    
    ;; Update vehicle with assigned driver
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle-data { current-driver: (some (get driver-address driver-data)) })
    )
    
    ;; Update driver with assigned vehicle
    (map-set drivers
      { driver-id: driver-id }
      (merge driver-data { current-vehicle: (some vehicle-id) })
    )
    
    (ok true)
  )
)

;; Create a new delivery route
(define-public (create-route
    (vehicle-id uint)
    (driver-id uint)
    (origin-address (string-ascii 200))
    (destination-address (string-ascii 200))
    (origin-lat int)
    (origin-lng int)
    (dest-lat int)
    (dest-lng int)
    (estimated-distance uint)
    (estimated-duration uint)
    (cargo-weight uint)
    (base-payment uint))
  (let
    (
      (route-id (var-get next-route-id))
      (vehicle-data (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR_VEHICLE_NOT_FOUND))
      (driver-data (unwrap! (map-get? drivers { driver-id: driver-id }) ERR_DRIVER_NOT_FOUND))
      (fuel-cost (calculate-fuel-cost estimated-distance (get fuel-efficiency vehicle-data)))
    )
    (asserts! (is-eq (get status vehicle-data) STATUS_IDLE) ERR_VEHICLE_UNAVAILABLE)
    (asserts! (<= cargo-weight (get capacity-kg vehicle-data)) ERR_UNAUTHORIZED)
    
    ;; Create route record
    (map-set routes
      { route-id: route-id }
      {
        vehicle-id: vehicle-id,
        driver-id: driver-id,
        origin-address: origin-address,
        destination-address: destination-address,
        origin-lat: origin-lat,
        origin-lng: origin-lng,
        dest-lat: dest-lat,
        dest-lng: dest-lng,
        estimated-distance: estimated-distance,
        estimated-duration: estimated-duration,
        actual-distance: none,
        actual-duration: none,
        cargo-weight: cargo-weight,
        status: STATUS_IDLE,
        created-at: block-height,
        started-at: none,
        completed-at: none,
        fuel-cost: fuel-cost,
        base-payment: base-payment
      }
    )
    
    (var-set next-route-id (+ route-id u1))
    (ok route-id)
  )
)

;; Start a delivery route
(define-public (start-route (route-id uint))
  (let
    (
      (route-data (unwrap! (map-get? routes { route-id: route-id }) ERR_ROUTE_NOT_FOUND))
      (vehicle-data (unwrap! (map-get? vehicles { vehicle-id: (get vehicle-id route-data) }) ERR_VEHICLE_NOT_FOUND))
      (driver-data (unwrap! (map-get? drivers { driver-id: (get driver-id route-data) }) ERR_DRIVER_NOT_FOUND))
    )
    (asserts! (is-eq (get driver-address driver-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status route-data) STATUS_IDLE) ERR_ROUTE_IN_PROGRESS)
    
    ;; Update route status
    (map-set routes
      { route-id: route-id }
      (merge route-data {
        status: STATUS_IN_TRANSIT,
        started-at: (some block-height)
      })
    )
    
    ;; Update vehicle status and location
    (map-set vehicles
      { vehicle-id: (get vehicle-id route-data) }
      (merge vehicle-data {
        status: STATUS_IN_TRANSIT,
        current-latitude: (get origin-lat route-data),
        current-longitude: (get origin-lng route-data)
      })
    )
    
    (ok true)
  )
)

;; Update vehicle location during transit
(define-public (update-location (vehicle-id uint) (latitude int) (longitude int))
  (let
    (
      (vehicle-data (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR_VEHICLE_NOT_FOUND))
    )
    (asserts! (is-some (get current-driver vehicle-data)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (unwrap! (get current-driver vehicle-data) ERR_UNAUTHORIZED) tx-sender) ERR_UNAUTHORIZED)
    
    ;; Update vehicle location
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle-data {
        current-latitude: latitude,
        current-longitude: longitude
      })
    )
    
    (ok true)
  )
)

;; Complete delivery and confirm
(define-public (complete-delivery
    (route-id uint)
    (actual-distance uint)
    (customer-signature (string-ascii 128))
    (delivery-notes (string-ascii 300))
    (customer-rating uint))
  (let
    (
      (route-data (unwrap! (map-get? routes { route-id: route-id }) ERR_ROUTE_NOT_FOUND))
      (vehicle-data (unwrap! (map-get? vehicles { vehicle-id: (get vehicle-id route-data) }) ERR_VEHICLE_NOT_FOUND))
      (driver-data (unwrap! (map-get? drivers { driver-id: (get driver-id route-data) }) ERR_DRIVER_NOT_FOUND))
      (actual-duration (- block-height (unwrap! (get started-at route-data) ERR_ROUTE_NOT_FOUND)))
    )
    (asserts! (is-eq (get driver-address driver-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status route-data) STATUS_IN_TRANSIT) ERR_INVALID_STATUS)
    (asserts! (<= customer-rating u5) ERR_UNAUTHORIZED)
    
    ;; Update route as completed
    (map-set routes
      { route-id: route-id }
      (merge route-data {
        status: STATUS_DELIVERED,
        completed-at: (some block-height),
        actual-distance: (some actual-distance),
        actual-duration: (some actual-duration)
      })
    )
    
    ;; Update vehicle status and mileage
    (map-set vehicles
      { vehicle-id: (get vehicle-id route-data) }
      (merge vehicle-data {
        status: STATUS_IDLE,
        current-latitude: (get dest-lat route-data),
        current-longitude: (get dest-lng route-data),
        total-mileage: (+ (get total-mileage vehicle-data) actual-distance)
      })
    )
    
    ;; Update driver stats
    (map-set drivers
      { driver-id: (get driver-id route-data) }
      (merge driver-data {
        total-deliveries: (+ (get total-deliveries driver-data) u1),
        last-activity: block-height
      })
    )
    
    ;; Record delivery confirmation
    (map-set delivery-confirmations
      { route-id: route-id }
      {
        customer-signature: customer-signature,
        delivery-photo-hash: "",
        delivery-notes: delivery-notes,
        confirmed-by: tx-sender,
        confirmation-time: block-height,
        customer-rating: customer-rating
      }
    )
    
    ;; Process driver payment
    (try! (process-driver-payment route-id))
    
    (ok true)
  )
)

;; Process payment to driver
(define-public (process-driver-payment (route-id uint))
  (let
    (
      (route-data (unwrap! (map-get? routes { route-id: route-id }) ERR_ROUTE_NOT_FOUND))
      (driver-data (unwrap! (map-get? drivers { driver-id: (get driver-id route-data) }) ERR_DRIVER_NOT_FOUND))
      (payment-id (var-get next-payment-id))
      (performance-bonus (calculate-performance-bonus route-id))
      (fuel-reimbursement (get fuel-cost route-data))
      (total-payment (+ (+ (get base-payment route-data) fuel-reimbursement) performance-bonus))
    )
    (asserts! (is-eq (get status route-data) STATUS_DELIVERED) ERR_INVALID_STATUS)
    
    ;; Transfer payment to driver
    (try! (as-contract (stx-transfer? total-payment tx-sender (get driver-address driver-data))))
    
    ;; Record payment
    (map-set driver-payments
      { payment-id: payment-id }
      {
        driver-id: (get driver-id route-data),
        route-id: route-id,
        base-payment: (get base-payment route-data),
        fuel-reimbursement: fuel-reimbursement,
        performance-bonus: performance-bonus,
        total-amount: total-payment,
        payment-date: block-height,
        processed: true
      }
    )
    
    ;; Update driver earnings
    (map-set drivers
      { driver-id: (get driver-id route-data) }
      (merge driver-data {
        total-earnings: (+ (get total-earnings driver-data) total-payment)
      })
    )
    
    ;; Update contract stats
    (var-set next-payment-id (+ payment-id u1))
    (var-set total-payments-made (+ (var-get total-payments-made) total-payment))
    
    (ok payment-id)
  )
)

;; Add fuel record
(define-public (add-fuel-record
    (vehicle-id uint)
    (record-id uint)
    (fuel-amount uint)
    (fuel-cost uint)
    (fuel-station (string-ascii 200))
    (odometer-reading uint)
    (route-id (optional uint)))
  (let
    (
      (vehicle-data (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) ERR_VEHICLE_NOT_FOUND))
      (driver-data (unwrap! (map-get? drivers { driver-id: u1 }) ERR_DRIVER_NOT_FOUND))
    )
    (asserts! (is-eq (unwrap! (get current-driver vehicle-data) ERR_UNAUTHORIZED) tx-sender) ERR_UNAUTHORIZED)
    
    (map-set fuel-records
      { vehicle-id: vehicle-id, record-id: record-id }
      {
        fuel-amount: fuel-amount,
        fuel-cost: fuel-cost,
        fuel-station: fuel-station,
        odometer-reading: odometer-reading,
        timestamp: block-height,
        driver-id: u1,
        route-id: route-id
      }
    )
    
    (var-set total-fuel-costs (+ (var-get total-fuel-costs) fuel-cost))
    (ok true)
  )
)

;; Read-only Functions

;; Get vehicle information
(define-read-only (get-vehicle (vehicle-id uint))
  (map-get? vehicles { vehicle-id: vehicle-id })
)

;; Get driver information
(define-read-only (get-driver (driver-id uint))
  (map-get? drivers { driver-id: driver-id })
)

;; Get route information
(define-read-only (get-route (route-id uint))
  (map-get? routes { route-id: route-id })
)

;; Get payment information
(define-read-only (get-payment (payment-id uint))
  (map-get? driver-payments { payment-id: payment-id })
)

;; Get delivery confirmation
(define-read-only (get-delivery-confirmation (route-id uint))
  (map-get? delivery-confirmations { route-id: route-id })
)

;; Get fleet statistics
(define-read-only (get-fleet-stats)
  {
    total-vehicles: (var-get total-vehicles),
    total-drivers: (var-get total-drivers),
    total-routes: (- (var-get next-route-id) u1),
    total-fuel-costs: (var-get total-fuel-costs),
    total-payments-made: (var-get total-payments-made),
    contract-balance: (var-get contract-balance)
  }
)

;; Get vehicle current location
(define-read-only (get-vehicle-location (vehicle-id uint))
  (match (map-get? vehicles { vehicle-id: vehicle-id })
    vehicle-data (some {
      latitude: (get current-latitude vehicle-data),
      longitude: (get current-longitude vehicle-data),
      status: (get status vehicle-data)
    })
    none
  )
)

;; Private Functions

;; Calculate fuel cost based on distance and efficiency
(define-private (calculate-fuel-cost (distance uint) (efficiency uint))
  (let
    (
      (fuel-needed (/ distance efficiency))
      (fuel-price u300) ;; Price per liter in microSTX
    )
    (* fuel-needed fuel-price)
  )
)

;; Calculate performance bonus based on delivery metrics
(define-private (calculate-performance-bonus (route-id uint))
  (let
    (
      (route-data (unwrap! (map-get? routes { route-id: route-id }) u0))
      (delivery-data (map-get? delivery-confirmations { route-id: route-id }))
    )
    (match delivery-data
      confirmation
      (let
        (
          (rating (get customer-rating confirmation))
          (on-time (match (get actual-duration route-data)
            actual (< actual (get estimated-duration route-data))
            false
          ))
        )
        (if (and (>= rating u4) on-time)
          u50000 ;; 50,000 microSTX bonus
          u0
        )
      )
      u0
    )
  )
)

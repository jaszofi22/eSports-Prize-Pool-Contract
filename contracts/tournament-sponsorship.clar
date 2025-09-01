;; Tournament Sponsorship Contract
;; Enables sponsors to contribute additional prize money to tournaments with brand visibility

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u300))
(define-constant ERR_SPONSOR_NOT_FOUND (err u301))
(define-constant ERR_TOURNAMENT_NOT_FOUND (err u302))
(define-constant ERR_INVALID_AMOUNT (err u303))
(define-constant ERR_ALREADY_SPONSORED (err u304))
(define-constant ERR_SPONSORSHIP_NOT_FOUND (err u305))
(define-constant ERR_INSUFFICIENT_FUNDS (err u306))
(define-constant ERR_TOURNAMENT_ENDED (err u307))

;; Data variables
(define-data-var sponsor-counter uint u0)
(define-data-var sponsorship-counter uint u0)

;; Sponsor profiles
(define-map sponsors
  { sponsor-id: uint }
  {
    sponsor-address: principal,
    company-name: (string-ascii 50),
    brand-logo-url: (string-ascii 100),
    website: (string-ascii 100),
    total-contributed: uint,
    tournaments-sponsored: uint,
    reputation-score: uint,
    verified: bool,
    registration-date: uint
  }
)

;; Tournament sponsorship records
(define-map tournament-sponsorships
  { sponsorship-id: uint }
  {
    tournament-id: uint,
    sponsor-id: uint,
    sponsor-address: principal,
    contribution-amount: uint,
    sponsorship-tier: (string-ascii 20), ;; "bronze", "silver", "gold", "platinum"
    brand-message: (string-ascii 200),
    created-date: uint,
    active: bool
  }
)

;; Sponsorship tiers and benefits
(define-map sponsorship-tiers
  { tier: (string-ascii 20) }
  {
    min-contribution: uint,
    max-brand-message-length: uint,
    logo-display-priority: uint,
    special-benefits: (string-ascii 100)
  }
)

;; Tournament sponsor listings
(define-map tournament-sponsors
  { tournament-id: uint }
  { sponsor-list: (list 20 uint) }
)

;; Sponsor tournament history
(define-map sponsor-history
  { sponsor-id: uint }
  { sponsored-tournaments: (list 50 uint) }
)

;; Initialize sponsorship tiers
(define-private (initialize-sponsorship-tiers)
  (begin
    (map-set sponsorship-tiers
      { tier: "bronze" }
      {
        min-contribution: u100000, ;; 0.1 STX
        max-brand-message-length: u50,
        logo-display-priority: u4,
        special-benefits: "Logo display in tournament listing"
      }
    )
    (map-set sponsorship-tiers
      { tier: "silver" }
      {
        min-contribution: u500000, ;; 0.5 STX
        max-brand-message-length: u100,
        logo-display-priority: u3,
        special-benefits: "Logo display + mention in announcements"
      }
    )
    (map-set sponsorship-tiers
      { tier: "gold" }
      {
        min-contribution: u1000000, ;; 1 STX
        max-brand-message-length: u150,
        logo-display-priority: u2,
        special-benefits: "Premium logo placement + custom message"
      }
    )
    (map-set sponsorship-tiers
      { tier: "platinum" }
      {
        min-contribution: u2000000, ;; 2 STX
        max-brand-message-length: u200,
        logo-display-priority: u1,
        special-benefits: "Title sponsorship + maximum visibility"
      }
    )
  )
)

;; Register as a sponsor
(define-public (register-sponsor 
  (company-name (string-ascii 50))
  (brand-logo-url (string-ascii 100))
  (website (string-ascii 100)))
  (let
    ((sponsor-id (+ (var-get sponsor-counter) u1)))
    (map-set sponsors
      { sponsor-id: sponsor-id }
      {
        sponsor-address: tx-sender,
        company-name: company-name,
        brand-logo-url: brand-logo-url,
        website: website,
        total-contributed: u0,
        tournaments-sponsored: u0,
        reputation-score: u100,
        verified: false,
        registration-date: stacks-block-height
      }
    )
    (var-set sponsor-counter sponsor-id)
    (ok sponsor-id)
  )
)

;; Sponsor a tournament
(define-public (sponsor-tournament 
  (tournament-id uint)
  (sponsor-id uint)
  (contribution-amount uint)
  (brand-message (string-ascii 200)))
  (let
    (
      (sponsor (unwrap! (map-get? sponsors { sponsor-id: sponsor-id }) ERR_SPONSOR_NOT_FOUND))
      (sponsorship-id (+ (var-get sponsorship-counter) u1))
      (sponsorship-tier (determine-sponsorship-tier contribution-amount))
      (tier-data (unwrap! (map-get? sponsorship-tiers { tier: sponsorship-tier }) ERR_INVALID_AMOUNT))
    )
    (asserts! (is-eq tx-sender (get sponsor-address sponsor)) ERR_NOT_AUTHORIZED)
    (asserts! (>= contribution-amount (get min-contribution tier-data)) ERR_INVALID_AMOUNT)
    (asserts! (<= (len brand-message) (get max-brand-message-length tier-data)) ERR_INVALID_AMOUNT)
    
    ;; Transfer contribution to contract
    (try! (stx-transfer? contribution-amount tx-sender (as-contract tx-sender)))
    
    ;; Create sponsorship record
    (map-set tournament-sponsorships
      { sponsorship-id: sponsorship-id }
      {
        tournament-id: tournament-id,
        sponsor-id: sponsor-id,
        sponsor-address: tx-sender,
        contribution-amount: contribution-amount,
        sponsorship-tier: sponsorship-tier,
        brand-message: brand-message,
        created-date: stacks-block-height,
        active: true
      }
    )
    
    ;; Update sponsor profile
    (map-set sponsors
      { sponsor-id: sponsor-id }
      (merge sponsor {
        total-contributed: (+ (get total-contributed sponsor) contribution-amount),
        tournaments-sponsored: (+ (get tournaments-sponsored sponsor) u1),
        reputation-score: (+ (get reputation-score sponsor) u10)
      })
    )
    
    ;; Add to tournament sponsor list
    (let
      (
        (current-sponsors (default-to (list) (get sponsor-list (map-get? tournament-sponsors { tournament-id: tournament-id }))))
        (updated-sponsors (unwrap! (as-max-len? (append current-sponsors sponsorship-id) u20) ERR_INVALID_AMOUNT))
      )
      (map-set tournament-sponsors
        { tournament-id: tournament-id }
        { sponsor-list: updated-sponsors }
      )
    )
    
    ;; Update sponsor history
    (let
      (
        (current-history (default-to (list) (get sponsored-tournaments (map-get? sponsor-history { sponsor-id: sponsor-id }))))
        (updated-history (unwrap! (as-max-len? (append current-history tournament-id) u50) ERR_INVALID_AMOUNT))
      )
      (map-set sponsor-history
        { sponsor-id: sponsor-id }
        { sponsored-tournaments: updated-history }
      )
    )
    
    (var-set sponsorship-counter sponsorship-id)
    (ok sponsorship-id)
  )
)

;; Distribute sponsor contributions to tournament prize pool
(define-public (distribute-sponsor-funds (tournament-id uint))
  (let
    (
      (tournament-sponsor-data (map-get? tournament-sponsors { tournament-id: tournament-id }))
      (total-contribution (calculate-total-sponsor-contribution tournament-id))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (asserts! (> total-contribution u0) ERR_INSUFFICIENT_FUNDS)
    
    ;; Transfer total sponsor contribution to main tournament contract
    (try! (as-contract (stx-transfer? total-contribution tx-sender CONTRACT_OWNER)))
    
    (ok total-contribution)
  )
)

;; Determine sponsorship tier based on contribution amount
(define-private (determine-sponsorship-tier (amount uint))
  (if (>= amount u2000000)
    "platinum"
    (if (>= amount u1000000)
      "gold"
      (if (>= amount u500000)
        "silver"
        "bronze")))
)

;; Calculate total sponsor contribution for a tournament
(define-private (calculate-total-sponsor-contribution (tournament-id uint))
  (let
    (
      (sponsor-data (map-get? tournament-sponsors { tournament-id: tournament-id }))
    )
    (match sponsor-data
      sponsors-list (fold add-sponsorship-amount (get sponsor-list sponsors-list) u0)
      u0
    )
  )
)

;; Helper function to add sponsorship amounts
(define-private (add-sponsorship-amount (sponsorship-id uint) (total uint))
  (let
    ((sponsorship (map-get? tournament-sponsorships { sponsorship-id: sponsorship-id })))
    (match sponsorship
      sponsor-data (+ total (get contribution-amount sponsor-data))
      total
    )
  )
)

;; Verify sponsor (only contract owner)
(define-public (verify-sponsor (sponsor-id uint))
  (let
    ((sponsor (unwrap! (map-get? sponsors { sponsor-id: sponsor-id }) ERR_SPONSOR_NOT_FOUND)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    
    (map-set sponsors
      { sponsor-id: sponsor-id }
      (merge sponsor { verified: true })
    )
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-sponsor (sponsor-id uint))
  (map-get? sponsors { sponsor-id: sponsor-id })
)

(define-read-only (get-sponsorship (sponsorship-id uint))
  (map-get? tournament-sponsorships { sponsorship-id: sponsorship-id })
)

(define-read-only (get-tournament-sponsors (tournament-id uint))
  (map-get? tournament-sponsors { tournament-id: tournament-id })
)

(define-read-only (get-sponsor-history (sponsor-id uint))
  (map-get? sponsor-history { sponsor-id: sponsor-id })
)

(define-read-only (get-sponsorship-tier-info (tier (string-ascii 20)))
  (map-get? sponsorship-tiers { tier: tier })
)

(define-read-only (get-sponsor-counter)
  (var-get sponsor-counter)
)

(define-read-only (get-sponsorship-counter)
  (var-get sponsorship-counter)
)

(define-read-only (get-tournament-total-sponsorship (tournament-id uint))
  (ok (calculate-total-sponsor-contribution tournament-id))
)

;; Initialize tiers on contract deployment
(initialize-sponsorship-tiers)

;; Player Reputation & Ranking System Contract
;; Tracks player performance across tournaments with skill ratings and reputation points

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_PLAYER_NOT_FOUND (err u201))
(define-constant ERR_INVALID_RATING (err u202))
(define-constant ERR_TOURNAMENT_NOT_EXISTS (err u203))
(define-constant ERR_ALREADY_RATED (err u204))
(define-constant ERR_INVALID_TIER (err u205))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u206))
(define-constant ERR_INVALID_PARAMETERS (err u207))

;; Player profile constants
(define-constant INITIAL_RATING u1000)
(define-constant MIN_RATING u100)
(define-constant MAX_RATING u3000)
(define-constant RATING_ADJUSTMENT u50)

;; Tier thresholds
(define-constant BRONZE_THRESHOLD u800)
(define-constant SILVER_THRESHOLD u1200)
(define-constant GOLD_THRESHOLD u1600)
(define-constant PLATINUM_THRESHOLD u2000)
(define-constant DIAMOND_THRESHOLD u2400)

;; Reputation rewards
(define-constant WIN_REPUTATION u100)
(define-constant PARTICIPATION_REPUTATION u25)
(define-constant TOP_3_BONUS u50)

;; Data variables
(define-data-var total-players uint u0)

;; Player profile map
(define-map player-profiles
  { player: principal }
  {
    skill-rating: uint,
    total-reputation: uint,
    tournaments-played: uint,
    tournaments-won: uint,
    current-tier: (string-ascii 10),
    last-activity-block: uint,
    total-earnings: uint,
    average-placement: uint
  }
)

;; Tournament results for rating calculations
(define-map tournament-results
  { tournament-id: uint, player: principal }
  {
    placement: uint,
    total-participants: uint,
    rating-change: int,
    reputation-earned: uint,
    recorded-block: uint
  }
)

;; Player match history
(define-map player-match-history
  { player: principal }
  { tournament-history: (list 50 uint) }
)

;; Tier requirements and restrictions
(define-map tier-restrictions
  { tier: (string-ascii 10) }
  {
    min-rating: uint,
    max-rating: uint,
    min-reputation: uint,
    tournament-access: (list 10 (string-ascii 20))
  }
)

;; Season leaderboard
(define-map season-leaderboard
  { season: uint }
  { top-players: (list 100 { player: principal, rating: uint, reputation: uint }) }
)

(define-data-var current-season uint u1)

;; Initialize tier restrictions
(define-private (initialize-tiers)
  (begin
    (map-set tier-restrictions
      { tier: "BRONZE" }
      {
        min-rating: u0,
        max-rating: BRONZE_THRESHOLD,
        min-reputation: u0,
        tournament-access: (list "casual" "beginner")
      }
    )
    (map-set tier-restrictions
      { tier: "SILVER" }
      {
        min-rating: BRONZE_THRESHOLD,
        max-rating: SILVER_THRESHOLD,
        min-reputation: u200,
        tournament-access: (list "casual" "competitive")
      }
    )
    (map-set tier-restrictions
      { tier: "GOLD" }
      {
        min-rating: SILVER_THRESHOLD,
        max-rating: GOLD_THRESHOLD,
        min-reputation: u500,
        tournament-access: (list "competitive" "premium")
      }
    )
    (map-set tier-restrictions
      { tier: "PLATINUM" }
      {
        min-rating: GOLD_THRESHOLD,
        max-rating: PLATINUM_THRESHOLD,
        min-reputation: u1000,
        tournament-access: (list "premium" "elite")
      }
    )
    (map-set tier-restrictions
      { tier: "DIAMOND" }
      {
        min-rating: PLATINUM_THRESHOLD,
        max-rating: MAX_RATING,
        min-reputation: u2000,
        tournament-access: (list "elite" "professional")
      }
    )
  )
)

;; Create or update player profile
(define-public (create-player-profile)
  (let
    (
      (existing-profile (map-get? player-profiles { player: tx-sender }))
    )
    (if (is-some existing-profile)
      (ok "Profile already exists")
      (begin
        (map-set player-profiles
          { player: tx-sender }
          {
            skill-rating: INITIAL_RATING,
            total-reputation: u0,
            tournaments-played: u0,
            tournaments-won: u0,
            current-tier: "SILVER",
            last-activity-block: stacks-block-height,
            total-earnings: u0,
            average-placement: u0
          }
        )
        (map-set player-match-history
          { player: tx-sender }
          { tournament-history: (list) }
        )
        (var-set total-players (+ (var-get total-players) u1))
        (ok "Profile created successfully")
      )
    )
  )
)

;; Record tournament result and update ratings
(define-public (record-tournament-result 
  (tournament-id uint)
  (player principal)
  (placement uint)
  (total-participants uint)
  (prize-earned uint))
  (let
    (
      (player-profile (unwrap! (map-get? player-profiles { player: player }) ERR_PLAYER_NOT_FOUND))
      (existing-result (map-get? tournament-results { tournament-id: tournament-id, player: player }))
      (rating-change (calculate-rating-change placement total-participants (get skill-rating player-profile)))
      (reputation-earned (calculate-reputation-reward placement total-participants))
      (new-rating (update-rating (get skill-rating player-profile) rating-change))
      (new-reputation (+ (get total-reputation player-profile) reputation-earned))
      (tournaments-played (+ (get tournaments-played player-profile) u1))
      (tournaments-won (if (is-eq placement u1) (+ (get tournaments-won player-profile) u1) (get tournaments-won player-profile)))
      (new-tier (calculate-tier new-rating new-reputation))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender player)) ERR_NOT_AUTHORIZED)
    (asserts! (is-none existing-result) ERR_ALREADY_RATED)
    (asserts! (and (> placement u0) (<= placement total-participants)) ERR_INVALID_PARAMETERS)
    
    ;; Record tournament result
    (map-set tournament-results
      { tournament-id: tournament-id, player: player }
      {
        placement: placement,
        total-participants: total-participants,
        rating-change: rating-change,
        reputation-earned: reputation-earned,
        recorded-block: stacks-block-height
      }
    )
    
    ;; Update player profile
    (map-set player-profiles
      { player: player }
      (merge player-profile {
        skill-rating: new-rating,
        total-reputation: new-reputation,
        tournaments-played: tournaments-played,
        tournaments-won: tournaments-won,
        current-tier: new-tier,
        last-activity-block: stacks-block-height,
        total-earnings: (+ (get total-earnings player-profile) prize-earned),
        average-placement: (calculate-average-placement placement tournaments-played (get average-placement player-profile))
      })
    )
    
    ;; Update match history
    (let
      (
        (current-history (default-to (list) (get tournament-history (map-get? player-match-history { player: player }))))
        (updated-history (unwrap! (as-max-len? (append current-history tournament-id) u50) ERR_INVALID_PARAMETERS))
      )
      (map-set player-match-history
        { player: player }
        { tournament-history: updated-history }
      )
    )
    
    (ok { 
      rating-change: rating-change, 
      reputation-earned: reputation-earned, 
      new-tier: new-tier 
    })
  )
)

;; Calculate rating change based on placement
(define-private (calculate-rating-change (placement uint) (total-participants uint) (current-rating uint))
  (let
    (
      (placement-ratio (/ (* placement u100) total-participants))
      (base-change RATING_ADJUSTMENT)
    )
    (if (<= placement u3)
      ;; Top 3 placement - positive rating change
      (if (is-eq placement u1)
        (to-int (* base-change u2)) ;; Winner gets double points
        (to-int base-change))
      ;; Lower placement - rating change based on performance
      (if (> placement-ratio u50)
        (* -1 (to-int base-change)) ;; Bottom half loses rating
        0) ;; Middle performers maintain rating
    )
  )
)

;; Calculate reputation reward based on placement
(define-private (calculate-reputation-reward (placement uint) (total-participants uint))
  (let
    (
      (base-reward PARTICIPATION_REPUTATION)
      (win-bonus (if (is-eq placement u1) WIN_REPUTATION u0))
      (top-three-bonus (if (<= placement u3) TOP_3_BONUS u0))
    )
    (+ base-reward win-bonus top-three-bonus)
  )
)

;; Update rating with bounds checking
(define-private (update-rating (current-rating uint) (rating-change int))
  (let
    (
      (new-rating 
        (if (> rating-change 0)
          (+ current-rating (to-uint rating-change))
          (if (>= current-rating (to-uint (* rating-change -1)))
            (- current-rating (to-uint (* rating-change -1)))
            MIN_RATING)))
    )
    (if (> new-rating MAX_RATING)
      MAX_RATING
      new-rating)
  )
)

;; Calculate player tier based on rating and reputation
(define-private (calculate-tier (rating uint) (reputation uint))
  (if (>= rating DIAMOND_THRESHOLD)
    "DIAMOND"
    (if (>= rating PLATINUM_THRESHOLD)
      "PLATINUM"
      (if (>= rating GOLD_THRESHOLD)
        "GOLD"
        (if (>= rating SILVER_THRESHOLD)
          "SILVER"
          "BRONZE"))))
)

;; Calculate average placement
(define-private (calculate-average-placement (new-placement uint) (tournaments-played uint) (current-average uint))
  (if (is-eq tournaments-played u1)
    new-placement
    (/ (+ (* current-average (- tournaments-played u1)) new-placement) tournaments-played))
)

;; Check if player can enter tournament tier
(define-public (can-enter-tournament-tier (player principal) (tournament-tier (string-ascii 20)))
  (let
    (
      (player-profile (unwrap! (map-get? player-profiles { player: player }) ERR_PLAYER_NOT_FOUND))
      (player-tier (get current-tier player-profile))
      (tier-data (map-get? tier-restrictions { tier: player-tier }))
    )
    (match tier-data
      restrictions 
        (ok (is-some (index-of? (get tournament-access restrictions) tournament-tier)))
      (ok false)
    )
  )
)

;; Get players in rating range for matchmaking
(define-read-only (get-players-in-rating-range (min-rating uint) (max-rating uint))
  (ok "Feature requires external indexing - check player profiles individually")
)

;; Get player profile
(define-read-only (get-player-profile (player principal))
  (map-get? player-profiles { player: player })
)

;; Get tournament result
(define-read-only (get-tournament-result (tournament-id uint) (player principal))
  (map-get? tournament-results { tournament-id: tournament-id, player: player })
)

;; Get player match history
(define-read-only (get-player-match-history (player principal))
  (map-get? player-match-history { player: player })
)

;; Get tier restrictions
(define-read-only (get-tier-restrictions (tier (string-ascii 10)))
  (map-get? tier-restrictions { tier: tier })
)

;; Get total registered players
(define-read-only (get-total-players)
  (var-get total-players)
)

;; Get current season
(define-read-only (get-current-season)
  (var-get current-season)
)

;; Initialize the contract
(initialize-tiers)

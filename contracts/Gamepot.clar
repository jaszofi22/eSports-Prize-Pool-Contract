(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_TOURNAMENT_NOT_FOUND (err u101))
(define-constant ERR_TOURNAMENT_ENDED (err u102))
(define-constant ERR_ALREADY_REGISTERED (err u103))
(define-constant ERR_INSUFFICIENT_STAKE (err u104))
(define-constant ERR_TOURNAMENT_NOT_ENDED (err u105))
(define-constant ERR_INVALID_WINNER (err u106))
(define-constant ERR_REWARDS_ALREADY_DISTRIBUTED (err u107))
(define-constant ERR_NOT_PARTICIPANT (err u108))
(define-constant ERR_INVALID_TOURNAMENT_ID (err u109))

(define-data-var tournament-counter uint u0)
(define-data-var platform-fee-percentage uint u5)

(define-map tournaments
  { tournament-id: uint }
  {
    name: (string-ascii 50),
    stake-amount: uint,
    max-participants: uint,
    current-participants: uint,
    prize-pool: uint,
    start-block: uint,
    end-block: uint,
    winner: (optional principal),
    rewards-distributed: bool,
    creator: principal
  }
)

(define-map participants
  { tournament-id: uint, participant: principal }
  {
    stake-paid: uint,
    registration-block: uint,
    reward-claimed: bool
  }
)

(define-map tournament-participants
  { tournament-id: uint }
  { participant-list: (list 100 principal) }
)

(define-map user-tournaments
  { user: principal }
  { tournament-ids: (list 50 uint) }
)

(define-public (create-tournament 
  (name (string-ascii 50))
  (stake-amount uint)
  (max-participants uint)
  (duration-blocks uint))
  (let
    (
      (tournament-id (+ (var-get tournament-counter) u1))
      (start-block stacks-block-height)
      (end-block (+ stacks-block-height duration-blocks))
    )
    (asserts! (> stake-amount u0) ERR_INSUFFICIENT_STAKE)
    (asserts! (and (> max-participants u1) (<= max-participants u100)) ERR_INVALID_TOURNAMENT_ID)
    (asserts! (> duration-blocks u0) ERR_INVALID_TOURNAMENT_ID)
    
    (map-set tournaments
      { tournament-id: tournament-id }
      {
        name: name,
        stake-amount: stake-amount,
        max-participants: max-participants,
        current-participants: u0,
        prize-pool: u0,
        start-block: start-block,
        end-block: end-block,
        winner: none,
        rewards-distributed: false,
        creator: tx-sender
      }
    )
    
    (map-set tournament-participants
      { tournament-id: tournament-id }
      { participant-list: (list) }
    )
    
    (var-set tournament-counter tournament-id)
    (ok tournament-id)
  )
)

(define-public (register-for-tournament (tournament-id uint))
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) ERR_TOURNAMENT_NOT_FOUND))
      (stake-amount (get stake-amount tournament))
      (current-participants (get current-participants tournament))
      (max-participants (get max-participants tournament))
      (end-block (get end-block tournament))
    )
    (asserts! (< stacks-block-height end-block) ERR_TOURNAMENT_ENDED)
    (asserts! (< current-participants max-participants) ERR_TOURNAMENT_ENDED)
    (asserts! (is-none (map-get? participants { tournament-id: tournament-id, participant: tx-sender })) ERR_ALREADY_REGISTERED)
    
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    (map-set participants
      { tournament-id: tournament-id, participant: tx-sender }
      {
        stake-paid: stake-amount,
        registration-block: stacks-block-height,
        reward-claimed: false
      }
    )
    
    (map-set tournaments
      { tournament-id: tournament-id }
      (merge tournament {
        current-participants: (+ current-participants u1),
        prize-pool: (+ (get prize-pool tournament) stake-amount)
      })
    )
    
    (let
      (
        (current-list (default-to (list) (get participant-list (map-get? tournament-participants { tournament-id: tournament-id }))))
        (updated-list (unwrap! (as-max-len? (append current-list tx-sender) u100) ERR_TOURNAMENT_NOT_FOUND))
      )
      (map-set tournament-participants
        { tournament-id: tournament-id }
        { participant-list: updated-list }
      )
    )
    
    (let
      (
        (user-tournaments-data (default-to (list) (get tournament-ids (map-get? user-tournaments { user: tx-sender }))))
        (updated-user-tournaments (unwrap! (as-max-len? (append user-tournaments-data tournament-id) u50) ERR_TOURNAMENT_NOT_FOUND))
      )
      (map-set user-tournaments
        { user: tx-sender }
        { tournament-ids: updated-user-tournaments }
      )
    )
    
    (ok true)
  )
)

(define-public (declare-winner (tournament-id uint) (winner principal))
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) ERR_TOURNAMENT_NOT_FOUND))
      (creator (get creator tournament))
      (end-block (get end-block tournament))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender creator)) ERR_NOT_AUTHORIZED)
    (asserts! (>= stacks-block-height end-block) ERR_TOURNAMENT_NOT_ENDED)
    (asserts! (is-some (map-get? participants { tournament-id: tournament-id, participant: winner })) ERR_INVALID_WINNER)
    (asserts! (not (get rewards-distributed tournament)) ERR_REWARDS_ALREADY_DISTRIBUTED)
    
    (map-set tournaments
      { tournament-id: tournament-id }
      (merge tournament { winner: (some winner) })
    )
    
    (ok true)
  )
)

(define-public (distribute-rewards (tournament-id uint))
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) ERR_TOURNAMENT_NOT_FOUND))
      (winner (unwrap! (get winner tournament) ERR_INVALID_WINNER))
      (prize-pool (get prize-pool tournament))
      (platform-fee (/ (* prize-pool (var-get platform-fee-percentage)) u100))
      (winner-reward (- prize-pool platform-fee))
      (creator (get creator tournament))
    )
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender creator)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get rewards-distributed tournament)) ERR_REWARDS_ALREADY_DISTRIBUTED)
    (asserts! (>= stacks-block-height (get end-block tournament)) ERR_TOURNAMENT_NOT_ENDED)
    
    (try! (as-contract (stx-transfer? winner-reward tx-sender winner)))
    (try! (as-contract (stx-transfer? platform-fee tx-sender CONTRACT_OWNER)))
    
    (map-set tournaments
      { tournament-id: tournament-id }
      (merge tournament { rewards-distributed: true })
    )
    
    (map-set participants
      { tournament-id: tournament-id, participant: winner }
      (merge (unwrap! (map-get? participants { tournament-id: tournament-id, participant: winner }) ERR_NOT_PARTICIPANT)
        { reward-claimed: true })
    )
    
    (ok winner-reward)
  )
)

(define-public (emergency-refund (tournament-id uint))
  (let
    (
      (tournament (unwrap! (map-get? tournaments { tournament-id: tournament-id }) ERR_TOURNAMENT_NOT_FOUND))
      (participant-data (unwrap! (map-get? participants { tournament-id: tournament-id, participant: tx-sender }) ERR_NOT_PARTICIPANT))
      (stake-amount (get stake-paid participant-data))
      (end-block (get end-block tournament))
    )
    (asserts! (> stacks-block-height (+ end-block u1440)) ERR_TOURNAMENT_NOT_ENDED)
    (asserts! (is-none (get winner tournament)) ERR_INVALID_WINNER)
    (asserts! (not (get reward-claimed participant-data)) ERR_REWARDS_ALREADY_DISTRIBUTED)
    
    (try! (as-contract (stx-transfer? stake-amount tx-sender tx-sender)))
    
    (map-set participants
      { tournament-id: tournament-id, participant: tx-sender }
      (merge participant-data { reward-claimed: true })
    )
    
    (ok stake-amount)
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-fee u20) ERR_INVALID_TOURNAMENT_ID)
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

(define-read-only (get-tournament (tournament-id uint))
  (map-get? tournaments { tournament-id: tournament-id })
)

(define-read-only (get-participant (tournament-id uint) (participant principal))
  (map-get? participants { tournament-id: tournament-id, participant: participant })
)

(define-read-only (get-tournament-participants (tournament-id uint))
  (map-get? tournament-participants { tournament-id: tournament-id })
)

(define-read-only (get-user-tournaments (user principal))
  (map-get? user-tournaments { user: user })
)

(define-read-only (get-tournament-counter)
  (var-get tournament-counter)
)

(define-read-only (get-platform-fee)
  (var-get platform-fee-percentage)
)

(define-read-only (is-tournament-active (tournament-id uint))
  (match (map-get? tournaments { tournament-id: tournament-id })
    tournament (< stacks-block-height (get end-block tournament))
    false
  )
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)
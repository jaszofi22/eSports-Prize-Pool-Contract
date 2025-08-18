# 🎮 Gamepot - eSports Prize Pool Contract

A decentralized eSports tournament platform built on Stacks blockchain where players stake STX to enter tournaments and compete for prize pools! 🏆

## 🚀 Features

- **Tournament Creation**: Create custom tournaments with configurable stakes and participant limits
- **Stake-to-Play**: Players stake STX tokens to enter tournaments
- **Prize Pool Management**: Automatic prize pool accumulation from participant stakes
- **Winner Declaration**: Tournament creators can declare winners after completion
- **Reward Distribution**: Automated prize distribution to winners
- **Emergency Refunds**: Safety mechanism for stuck tournaments
- **Platform Fees**: Configurable platform fee system (default 5%)

## 📋 Contract Functions

### Public Functions

#### `create-tournament`
Creates a new tournament with specified parameters.
```clarity
(create-tournament "Tournament Name" stake-amount max-participants duration-blocks)
```

#### `register-for-tournament`
Register and stake STX to participate in a tournament.
```clarity
(register-for-tournament tournament-id)
```

#### `declare-winner`
Declare the winner of a completed tournament (creator/owner only).
```clarity
(declare-winner tournament-id winner-principal)
```

#### `distribute-rewards`
Distribute prize pool to the declared winner (creator/owner only).
```clarity
(distribute-rewards tournament-id)
```

#### `emergency-refund`
Claim refund if tournament is stuck without a winner (24 hours after end).
```clarity
(emergency-refund tournament-id)
```

#### `set-platform-fee`
Update platform fee percentage (contract owner only).
```clarity
(set-platform-fee new-fee-percentage)
```

### Read-Only Functions

- `get-tournament` - Get tournament details
- `get-participant` - Get participant information
- `get-tournament-participants` - Get list of tournament participants
- `get-user-tournaments` - Get tournaments a user has joined
- `get-tournament-counter` - Get total number of tournaments created
- `get-platform-fee` - Get current platform fee percentage
- `is-tournament-active` - Check if tournament is still accepting registrations
- `get-contract-balance` - Get contract's STX balance

## 🎯 Usage Example

1. **Create Tournament**:
   ```clarity
   (contract-call? .Gamepot create-tournament "Weekly CS:GO Cup" u1000000 u16 u1440)
   ```

2. **Register for Tournament**:
   ```clarity
   (contract-call? .Gamepot register-for-tournament u1)
   ```

3. **Declare Winner** (after tournament ends):
   ```clarity
   (contract-call? .Gamepot declare-winner u1 'SP1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE)
   ```

4. **Distribute Rewards**:
   ```clarity
   (contract-call? .Gamepot distribute-rewards u1)
   ```

## 🔧 Development

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## 🛡️ Security Features

- ✅ Authorization checks for sensitive operations
- ✅ Tournament state validation
- ✅ Duplicate registration prevention
- ✅ Emergency refund mechanism
- ✅ Platform fee limits (max 20%)
- ✅ Participant limit enforcement

## 📊 Tournament Lifecycle

1. **Creation** 🎯 - Tournament creator sets parameters
2. **Registration** 📝 - Players stake STX to join
3. **Competition** ⚔️ - Tournament runs off-chain
4. **Winner Declaration** 🏅 - Creator declares winner
5. **Reward Distribution** 💰 - Winner receives prize pool minus platform fee

## 🎮 Perfect For

- eSports tournaments
- Gaming competitions  
- Skill-based contests
- Community events
- Prize pool management


# 🏦 Pension Savings Vault

A secure smart contract for long-term pension savings on the Stacks blockchain, designed to help individuals and employers build retirement funds through time-locked deposits.

## 📋 Overview

The Pension Savings Vault enables:
- 💰 Individual pension contributions with automatic fee collection
- 🏢 Employer-sponsored retirement contributions  
- 🔒 Time-locked funds until retirement eligibility
- 📊 Vesting calculations for early withdrawal options
- 👨‍💼 Administrative controls for approved employers

## 🚀 Key Features

### Core Functionality
- **Vault Creation**: Users create individual pension vaults with retirement timeline
- **Deposits**: Minimum deposit requirements with configurable fees
- **Employer Contributions**: Approved employers can contribute to employee accounts
- **Partial Withdrawals**: Limited early withdrawals (25% max) before retirement
- **Full Retirement Withdrawal**: Complete balance access after retirement age
- **Vesting Calculations**: Proportional vesting based on time elapsed

### Security Features
- **Time Locks**: Funds locked until retirement block height (210,240 blocks)
- **Access Control**: Owner-only administrative functions
- **Withdrawal Limits**: Prevents excessive early withdrawals
- **Transfer Protection**: Secure STX transfers with error handling

## 📖 Usage Instructions

### For Individual Users

#### 1. Create a Vault 🆕
```clarity
(contract-call? .pension-savings-vault create-vault)
```

#### 2. Make Deposits 💵
```clarity
(contract-call? .pension-savings-vault deposit u1000000) ;; 1 STX minimum
```

#### 3. Check Vault Status 📊
```clarity
(contract-call? .pension-savings-vault get-vault 'SP1234...)
```

#### 4. Partial Withdrawal 🏧
```clarity
(contract-call? .pension-savings-vault partial-withdrawal u250000) ;; Max 25%
```

#### 5. Retirement Withdrawal 🎯
```clarity
(contract-call? .pension-savings-vault withdraw-at-retirement)
```

### For Employers

#### 1. Get Approval 📝
Contact contract owner to approve your principal with contribution rate.

#### 2. Contribute to Employee 💼
```clarity
(contract-call? .pension-savings-vault employer-contribute 'SP1234... u500000)
```

### For Contract Administrators

#### Approve Employer 👨‍💼
```clarity
(contract-call? .pension-savings-vault approve-employer 'SP5678... u500) ;; 5% rate
```

#### Update Fee Rate 💹
```clarity
(contract-call? .pension-savings-vault update-fee-rate u150) ;; 1.5%
```

## 🔧 Contract Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `MIN_DEPOSIT` | 1,000,000 | Minimum deposit (1 STX) |
| `RETIREMENT_AGE_BLOCKS` | 210,240 | ~4 years retirement period |
| `MAX_WITHDRAWAL_PERCENTAGE` | 25% | Max early withdrawal |
| `DEFAULT_FEE_RATE` | 1% | Initial contract fee |

## 📚 Read-Only Functions

- `get-vault(owner)`: Retrieve vault information
- `get-total-vaults()`: Total number of vaults created
- `get-total-locked-funds()`: Total STX locked in contract
- `calculate-vesting-amount(owner)`: Calculate available vested amount
- `is-retirement-eligible(owner)`: Check retirement eligibility

## ⚠️ Error Codes

| Code | Description |
|------|-------------|
| `u100` | Unauthorized access |
| `u101` | Invalid amount |
| `u102` | Insufficient balance |
| `u103` | Too early for withdrawal |
| `u104` | Already withdrawn |
| `u105` | Vault not found |
| `u106` | Below minimum deposit |
| `u107` | Exceeds withdrawal limit |
| `u108` | Transfer failed |

## 🛡️ Security Considerations

- Funds are locked until retirement block height
- Only vault owners can withdraw their funds
- Employer contributions require pre-approval
- Administrative functions restricted to contract owner
- All transfers include error handling

## 🚧 Development Setup

1. Clone the repository
2. Install Clarinet: `npm install -g @hirosystems/clarinet-cli`
3. Run tests: `clarinet test`
4. Check contract: `clarinet check`
5. Deploy locally: `clarinet integrate`

## 📈 Contract Stats

- **Lines of Code**: 310+ 
- **Functions**: 12 public, 6 read-only
- **Data Maps**: 3 storage maps
- **Variables**: 3 contract variables


## 📄 License

This project is open source and available under the MIT License.

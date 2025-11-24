(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_INSUFFICIENT_BALANCE (err u102))
(define-constant ERR_TOO_EARLY (err u103))
(define-constant ERR_ALREADY_WITHDRAWN (err u104))
(define-constant ERR_VAULT_NOT_FOUND (err u105))
(define-constant ERR_MINIMUM_DEPOSIT (err u106))
(define-constant ERR_WITHDRAWAL_LIMIT (err u107))
(define-constant ERR_TRANSFER_FAILED (err u108))
(define-constant ERR_RECURRING_NOT_FOUND (err u109))
(define-constant ERR_INSUFFICIENT_ALLOWANCE (err u110))

(define-constant MIN_DEPOSIT u1000000)
(define-constant RETIREMENT_AGE_BLOCKS u210240)
(define-constant MAX_WITHDRAWAL_PERCENTAGE u25)

(define-map vaults
    { owner: principal }
    {
        balance: uint,
        creation-block: uint,
        last-deposit-block: uint,
        retirement-block: uint,
        total-deposited: uint,
        withdrawn: bool,
    }
)

(define-map employers
    { employer: principal }
    {
        is-approved: bool,
        contribution-rate: uint,
        total-contributed: uint,
    }
)

(define-map employee-employer
    { employee: principal }
    { employer: principal }
)

(define-map recurring-deposits
    { owner: principal }
    {
        amount: uint,
        frequency-blocks: uint,
        next-deposit-block: uint,
        is-active: bool,
        total-executed: uint,
    }
)

(define-map beneficiaries
    { owner: principal }
    { beneficiary: principal }
)

(define-data-var total-vaults uint u0)
(define-data-var total-locked-funds uint u0)
(define-data-var contract-fee-rate uint u100)

(define-read-only (get-vault (owner principal))
    (map-get? vaults { owner: owner })
)

(define-read-only (get-employer-info (employer principal))
    (map-get? employers { employer: employer })
)

(define-read-only (get-employee-employer (employee principal))
    (map-get? employee-employer { employee: employee })
)

(define-read-only (get-total-vaults)
    (var-get total-vaults)
)

(define-read-only (get-total-locked-funds)
    (var-get total-locked-funds)
)

(define-read-only (get-contract-fee-rate)
    (var-get contract-fee-rate)
)

(define-read-only (get-recurring-deposit (owner principal))
    (map-get? recurring-deposits { owner: owner })
)

(define-read-only (get-beneficiary (owner principal))
    (map-get? beneficiaries { owner: owner })
)

(define-read-only (is-recurring-deposit-due (owner principal))
    (match (get-recurring-deposit owner)
        recurring-data (let (
                (current-block stacks-block-height)
                (next-deposit-block (get next-deposit-block recurring-data))
                (is-active (get is-active recurring-data))
            )
            (and is-active (<= next-deposit-block current-block))
        )
        false
    )
)

(define-read-only (calculate-vesting-amount (owner principal))
    (match (get-vault owner)
        vault-data (let (
                (current-block stacks-block-height)
                (creation-block (get creation-block vault-data))
                (retirement-block (get retirement-block vault-data))
                (balance (get balance vault-data))
                (blocks-passed (- current-block creation-block))
                (total-vesting-blocks (- retirement-block creation-block))
            )
            (if (>= current-block retirement-block)
                (ok balance)
                (if (< blocks-passed u0)
                    (ok u0)
                    (ok (/ (* balance blocks-passed) total-vesting-blocks))
                )
            )
        )
        (err ERR_VAULT_NOT_FOUND)
    )
)

(define-read-only (is-retirement-eligible (owner principal))
    (match (get-vault owner)
        vault-data (let (
                (current-block stacks-block-height)
                (retirement-block (get retirement-block vault-data))
            )
            (>= current-block retirement-block)
        )
        false
    )
)

(define-public (create-vault)
    (let (
            (current-block stacks-block-height)
            (retirement-block (+ current-block RETIREMENT_AGE_BLOCKS))
        )
        (asserts! (is-none (get-vault tx-sender)) ERR_UNAUTHORIZED)
        (map-set vaults { owner: tx-sender } {
            balance: u0,
            creation-block: current-block,
            last-deposit-block: current-block,
            retirement-block: retirement-block,
            total-deposited: u0,
            withdrawn: false,
        })
        (var-set total-vaults (+ (var-get total-vaults) u1))
        (ok true)
    )
)

(define-public (deposit (amount uint))
    (let (
            (current-block stacks-block-height)
            (fee (/ (* amount (var-get contract-fee-rate)) u10000))
            (net-amount (- amount fee))
        )
        (asserts! (>= amount MIN_DEPOSIT) ERR_MINIMUM_DEPOSIT)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (match (get-vault tx-sender)
            vault-data (begin
                (match (stx-transfer? amount tx-sender (as-contract tx-sender))
                    success (begin
                        (map-set vaults { owner: tx-sender } {
                            balance: (+ (get balance vault-data) net-amount),
                            creation-block: (get creation-block vault-data),
                            last-deposit-block: current-block,
                            retirement-block: (get retirement-block vault-data),
                            total-deposited: (+ (get total-deposited vault-data) net-amount),
                            withdrawn: (get withdrawn vault-data),
                        })
                        (var-set total-locked-funds
                            (+ (var-get total-locked-funds) net-amount)
                        )
                        (ok true)
                    )
                    error
                    ERR_TRANSFER_FAILED
                )
            )
            ERR_VAULT_NOT_FOUND
        )
    )
)

(define-public (employer-contribute
        (employee principal)
        (amount uint)
    )
    (let ((current-block stacks-block-height))
        (match (get-employer-info tx-sender)
            employer-info (begin
                (asserts! (get is-approved employer-info) ERR_UNAUTHORIZED)
                (asserts! (> amount u0) ERR_INVALID_AMOUNT)
                (match (get-vault employee)
                    vault-data (begin
                        (match (stx-transfer? amount tx-sender (as-contract tx-sender))
                            success (begin
                                (map-set vaults { owner: employee } {
                                    balance: (+ (get balance vault-data) amount),
                                    creation-block: (get creation-block vault-data),
                                    last-deposit-block: current-block,
                                    retirement-block: (get retirement-block vault-data),
                                    total-deposited: (+ (get total-deposited vault-data) amount),
                                    withdrawn: (get withdrawn vault-data),
                                })
                                (map-set employers { employer: tx-sender } {
                                    is-approved: (get is-approved employer-info),
                                    contribution-rate: (get contribution-rate employer-info),
                                    total-contributed: (+ (get total-contributed employer-info)
                                        amount
                                    ),
                                })
                                (map-set employee-employer { employee: employee } { employer: tx-sender })
                                (var-set total-locked-funds
                                    (+ (var-get total-locked-funds) amount)
                                )
                                (ok true)
                            )
                            error
                            ERR_TRANSFER_FAILED
                        )
                    )
                    ERR_VAULT_NOT_FOUND
                )
            )
            ERR_UNAUTHORIZED
        )
    )
)

(define-public (partial-withdrawal (amount uint))
    (let ((current-block stacks-block-height))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (match (get-vault tx-sender)
            vault-data (let (
                    (balance (get balance vault-data))
                    (max-withdrawal (/ (* balance MAX_WITHDRAWAL_PERCENTAGE) u100))
                )
                (asserts! (not (get withdrawn vault-data)) ERR_ALREADY_WITHDRAWN)
                (asserts! (<= amount max-withdrawal) ERR_WITHDRAWAL_LIMIT)
                (asserts! (<= amount balance) ERR_INSUFFICIENT_BALANCE)
                (match (as-contract (stx-transfer? amount tx-sender tx-sender))
                    success (begin
                        (map-set vaults { owner: tx-sender } {
                            balance: (- balance amount),
                            creation-block: (get creation-block vault-data),
                            last-deposit-block: (get last-deposit-block vault-data),
                            retirement-block: (get retirement-block vault-data),
                            total-deposited: (get total-deposited vault-data),
                            withdrawn: false,
                        })
                        (var-set total-locked-funds
                            (- (var-get total-locked-funds) amount)
                        )
                        (ok true)
                    )
                    error
                    ERR_TRANSFER_FAILED
                )
            )
            ERR_VAULT_NOT_FOUND
        )
    )
)

(define-public (withdraw-at-retirement)
    (let ((current-block stacks-block-height))
        (match (get-vault tx-sender)
            vault-data (let (
                    (balance (get balance vault-data))
                    (retirement-block (get retirement-block vault-data))
                )
                (asserts! (>= current-block retirement-block) ERR_TOO_EARLY)
                (asserts! (not (get withdrawn vault-data)) ERR_ALREADY_WITHDRAWN)
                (asserts! (> balance u0) ERR_INSUFFICIENT_BALANCE)
                (match (as-contract (stx-transfer? balance tx-sender tx-sender))
                    success (begin
                        (map-set vaults { owner: tx-sender } {
                            balance: u0,
                            creation-block: (get creation-block vault-data),
                            last-deposit-block: (get last-deposit-block vault-data),
                            retirement-block: retirement-block,
                            total-deposited: (get total-deposited vault-data),
                            withdrawn: true,
                        })
                        (var-set total-locked-funds
                            (- (var-get total-locked-funds) balance)
                        )
                        (ok true)
                    )
                    error
                    ERR_TRANSFER_FAILED
                )
            )
            ERR_VAULT_NOT_FOUND
        )
    )
)

(define-public (approve-employer
        (employer principal)
        (contribution-rate uint)
    )
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (map-set employers { employer: employer } {
            is-approved: true,
            contribution-rate: contribution-rate,
            total-contributed: u0,
        })
        (ok true)
    )
)

(define-public (revoke-employer (employer principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (match (get-employer-info employer)
            employer-info (begin
                (map-set employers { employer: employer } {
                    is-approved: false,
                    contribution-rate: (get contribution-rate employer-info),
                    total-contributed: (get total-contributed employer-info),
                })
                (ok true)
            )
            ERR_VAULT_NOT_FOUND
        )
    )
)

(define-public (update-fee-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= new-rate u1000) ERR_INVALID_AMOUNT)
        (var-set contract-fee-rate new-rate)
        (ok true)
    )
)

(define-public (set-beneficiary (beneficiary principal))
    (begin
        (asserts! (is-some (get-vault tx-sender)) ERR_VAULT_NOT_FOUND)
        (map-set beneficiaries { owner: tx-sender } { beneficiary: beneficiary })
        (ok true)
    )
)

(define-public (beneficiary-withdraw (owner principal))
    (let ((current-block stacks-block-height))
        (match (map-get? beneficiaries { owner: owner })
            beneficiary-data (let ((beneficiary (get beneficiary beneficiary-data)))
                (asserts! (is-eq tx-sender beneficiary) ERR_UNAUTHORIZED)
                (match (get-vault owner)
                    vault-data (let (
                            (balance (get balance vault-data))
                            (retirement-block (get retirement-block vault-data))
                        )
                        (asserts! (>= current-block retirement-block)
                            ERR_TOO_EARLY
                        )
                        (asserts! (not (get withdrawn vault-data))
                            ERR_ALREADY_WITHDRAWN
                        )
                        (asserts! (> balance u0) ERR_INSUFFICIENT_BALANCE)
                        (match (as-contract (stx-transfer? balance tx-sender beneficiary))
                            success (begin
                                (map-set vaults { owner: owner } {
                                    balance: u0,
                                    creation-block: (get creation-block vault-data),
                                    last-deposit-block: (get last-deposit-block vault-data),
                                    retirement-block: retirement-block,
                                    total-deposited: (get total-deposited vault-data),
                                    withdrawn: true,
                                })
                                (var-set total-locked-funds
                                    (- (var-get total-locked-funds) balance)
                                )
                                (ok true)
                            )
                            error
                            ERR_TRANSFER_FAILED
                        )
                    )
                    ERR_VAULT_NOT_FOUND
                )
            )
            ERR_UNAUTHORIZED
        )
    )
)

(define-public (setup-recurring-deposit
        (amount uint)
        (frequency-blocks uint)
    )
    (let ((current-block stacks-block-height))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= amount MIN_DEPOSIT) ERR_MINIMUM_DEPOSIT)
        (asserts! (> frequency-blocks u0) ERR_INVALID_AMOUNT)
        (asserts! (is-some (get-vault tx-sender)) ERR_VAULT_NOT_FOUND)
        (map-set recurring-deposits { owner: tx-sender } {
            amount: amount,
            frequency-blocks: frequency-blocks,
            next-deposit-block: (+ current-block frequency-blocks),
            is-active: true,
            total-executed: u0,
        })
        (ok true)
    )
)

(define-public (execute-recurring-deposit (owner principal))
    (let ((current-block stacks-block-height))
        (match (get-recurring-deposit owner)
            recurring-data (let (
                    (amount (get amount recurring-data))
                    (frequency-blocks (get frequency-blocks recurring-data))
                    (next-deposit-block (get next-deposit-block recurring-data))
                    (is-active (get is-active recurring-data))
                    (total-executed (get total-executed recurring-data))
                    (fee (/ (* amount (var-get contract-fee-rate)) u10000))
                    (net-amount (- amount fee))
                )
                (asserts! is-active ERR_UNAUTHORIZED)
                (asserts! (<= next-deposit-block current-block) ERR_TOO_EARLY)
                (match (get-vault owner)
                    vault-data (begin
                        (match (stx-transfer? amount tx-sender (as-contract tx-sender))
                            success (begin
                                (map-set vaults { owner: owner } {
                                    balance: (+ (get balance vault-data) net-amount),
                                    creation-block: (get creation-block vault-data),
                                    last-deposit-block: current-block,
                                    retirement-block: (get retirement-block vault-data),
                                    total-deposited: (+ (get total-deposited vault-data)
                                        net-amount
                                    ),
                                    withdrawn: (get withdrawn vault-data),
                                })
                                (map-set recurring-deposits { owner: owner } {
                                    amount: amount,
                                    frequency-blocks: frequency-blocks,
                                    next-deposit-block: (+ current-block frequency-blocks),
                                    is-active: is-active,
                                    total-executed: (+ total-executed u1),
                                })
                                (var-set total-locked-funds
                                    (+ (var-get total-locked-funds) net-amount)
                                )
                                (ok true)
                            )
                            error
                            ERR_TRANSFER_FAILED
                        )
                    )
                    ERR_VAULT_NOT_FOUND
                )
            )
            ERR_RECURRING_NOT_FOUND
        )
    )
)

(define-public (pause-recurring-deposit)
    (match (get-recurring-deposit tx-sender)
        recurring-data (begin
            (map-set recurring-deposits { owner: tx-sender } {
                amount: (get amount recurring-data),
                frequency-blocks: (get frequency-blocks recurring-data),
                next-deposit-block: (get next-deposit-block recurring-data),
                is-active: false,
                total-executed: (get total-executed recurring-data),
            })
            (ok true)
        )
        ERR_RECURRING_NOT_FOUND
    )
)

(define-public (resume-recurring-deposit)
    (let ((current-block stacks-block-height))
        (match (get-recurring-deposit tx-sender)
            recurring-data (begin
                (map-set recurring-deposits { owner: tx-sender } {
                    amount: (get amount recurring-data),
                    frequency-blocks: (get frequency-blocks recurring-data),
                    next-deposit-block: (+ current-block (get frequency-blocks recurring-data)),
                    is-active: true,
                    total-executed: (get total-executed recurring-data),
                })
                (ok true)
            )
            ERR_RECURRING_NOT_FOUND
        )
    )
)

(define-public (update-recurring-amount (new-amount uint))
    (begin
        (asserts! (> new-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= new-amount MIN_DEPOSIT) ERR_MINIMUM_DEPOSIT)
        (match (get-recurring-deposit tx-sender)
            recurring-data (begin
                (map-set recurring-deposits { owner: tx-sender } {
                    amount: new-amount,
                    frequency-blocks: (get frequency-blocks recurring-data),
                    next-deposit-block: (get next-deposit-block recurring-data),
                    is-active: (get is-active recurring-data),
                    total-executed: (get total-executed recurring-data),
                })
                (ok true)
            )
            ERR_RECURRING_NOT_FOUND
        )
    )
)

(define-public (emergency-pause)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (ok true)
    )
)

(define-read-only (get-collectable-fees)
    (let (
            (contract (as-contract tx-sender))
            (bal (stx-get-balance contract))
            (locked (var-get total-locked-funds))
        )
        (if (> bal locked)
            (- bal locked)
            u0
        )
    )
)

(define-public (withdraw-fees (amount uint))
    (let (
            (caller tx-sender)
            (contract (as-contract tx-sender))
            (bal (stx-get-balance contract))
            (locked (var-get total-locked-funds))
            (available (if (> bal locked)
                (- bal locked)
                u0
            ))
        )
        (asserts! (is-eq caller CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount available) ERR_INSUFFICIENT_BALANCE)
        (as-contract (match (stx-transfer? amount tx-sender caller)
            success (ok true)
            error
            ERR_TRANSFER_FAILED
        ))
    )
)

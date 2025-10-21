# SmartTerms

A dynamic payment terms protocol built on the Stacks blockchain that integrates credit scoring with automated discount and penalty application for invoice management.

## Overview

SmartTerms is a Clarity smart contract that manages payment terms for invoices with credit-based discounts and late payment penalties. The protocol automatically calculates payment discounts based on customer credit scores and applies penalties for late payments, creating a transparent and automated accounts receivable system.

## Features

- **Credit Score Integration**: Manages customer credit scores on a 0-1000 scale with four tiers (Excellent, Good, Fair, Poor)
- **Automated Discount Application**: Automatically applies discounts to invoices based on debtor credit scores
- **Late Payment Penalties**: Calculates and applies penalties for overdue invoices with configurable daily rates
- **Flexible Payment Terms**: Customizable payment periods and credit limits per customer
- **Invoice Management**: Complete lifecycle management from creation to payment
- **Multi-Party Authorization**: Role-based access control for contract owner, creditors, and debtors
- **Payment Tracking**: Records payment dates, amounts, and penalties applied
- **External Payment Support**: Allows creditors to mark invoices as paid for off-chain settlements

## Technical Specifications

### Blockchain
- **Platform**: Stacks Blockchain
- **Language**: Clarity
- **Clarity Version**: 3
- **Epoch**: Latest

### Credit Score Tiers

| Tier | Score Range | Discount Rate |
|------|-------------|---------------|
| Excellent | 850-1000 | 3.0% |
| Good | 700-849 | 1.5% |
| Fair | 600-699 | 0.5% |
| Poor | 0-599 | 0.0% |

### Penalty Configuration

- **Daily Penalty Rate**: 0.1% per day late
- **Maximum Penalty**: 20% of invoice amount
- **Calculation**: Compounds daily from due date

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Action restricted to contract owner |
| u101 | err-not-found | Invoice or record not found |
| u102 | err-already-exists | Record already exists |
| u103 | err-invalid-amount | Invalid amount specified |
| u104 | err-invalid-credit-score | Credit score out of valid range |
| u105 | err-already-paid | Invoice already marked as paid |
| u106 | err-unauthorized | Caller not authorized for action |
| u107 | err-invalid-terms | Invalid payment terms |
| u108 | err-payment-not-due | Payment not yet due |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16.0.0 or higher (for testing)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd SmartTerms
```

2. Navigate to the contract directory:
```bash
cd SmartTerms_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify the contract:
```bash
clarinet check
```

5. Run tests:
```bash
clarinet test
```

## Usage Examples

### Setting Credit Scores

Only the contract owner can set or update customer credit scores:

```clarity
(contract-call? .SmartTerms set-credit-score 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 750)
```

### Configuring Payment Terms

Contract owner configures payment terms for a customer:

```clarity
(contract-call? .SmartTerms configure-payment-terms
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
    u30    ;; 30-day payment period
    u100000 ;; Credit limit
)
```

### Creating an Invoice

Any principal can create an invoice for a debtor:

```clarity
(contract-call? .SmartTerms create-invoice
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 ;; debtor
    u10000  ;; amount (in micro-STX or base units)
    u30     ;; payment period in blocks
)
```

The contract will:
1. Look up the debtor's credit score
2. Calculate applicable discount
3. Apply discount to determine final amount
4. Calculate due date (current block + payment period)
5. Return invoice ID

### Paying an Invoice

Debtor pays an invoice (penalties auto-calculated if late):

```clarity
(contract-call? .SmartTerms pay-invoice u1)
```

Returns:
```clarity
{
    invoice-id: u1,
    amount-paid: u9700, ;; Original amount minus discount plus any penalties
    penalty-applied: u0,
    days-late: u0
}
```

### Marking Invoice as Paid (External Payment)

Creditor marks invoice as paid for off-chain payments:

```clarity
(contract-call? .SmartTerms mark-invoice-paid u1 u9700)
```

### Querying Invoice Details

```clarity
(contract-call? .SmartTerms get-invoice u1)
```

Returns:
```clarity
(some {
    creditor: 'SP...,
    debtor: 'SP...,
    amount: u10000,
    due-date: u1230,
    credit-score: u750,
    discount-rate: u150,
    final-amount: u9850,
    paid: false,
    payment-date: none,
    payment-amount: none
})
```

### Calculating Payment Amount

Check what amount is due including any late penalties:

```clarity
(contract-call? .SmartTerms calculate-payment-amount u1)
```

Returns:
```clarity
{
    base-amount: u10000,
    discounted-amount: u9850,
    penalty: u0,
    total-amount: u9850,
    days-late: u0
}
```

### Checking Credit Score

```clarity
(contract-call? .SmartTerms get-credit-score 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Checking if Invoice is Overdue

```clarity
(contract-call? .SmartTerms is-invoice-overdue u1)
```

## Contract Functions Documentation

### Public Functions

#### set-credit-score
```clarity
(define-public (set-credit-score (customer principal) (score uint)))
```
Sets or updates a customer's credit score. Score must be between 0-1000.

**Authorization**: Contract owner only
**Parameters**:
- `customer`: Principal address of the customer
- `score`: Credit score (0-1000)

**Returns**: `(ok true)` on success

---

#### configure-payment-terms
```clarity
(define-public (configure-payment-terms (customer principal) (payment-period uint) (credit-limit uint)))
```
Configures payment terms for a customer.

**Authorization**: Contract owner only
**Parameters**:
- `customer`: Principal address of the customer
- `payment-period`: Default payment period in blocks
- `credit-limit`: Maximum credit limit

**Returns**: `(ok true)` on success

---

#### create-invoice
```clarity
(define-public (create-invoice (debtor principal) (amount uint) (payment-period uint)))
```
Creates a new invoice with automatic discount calculation.

**Authorization**: Any principal (becomes creditor)
**Parameters**:
- `debtor`: Principal address of the debtor
- `amount`: Invoice amount in base units
- `payment-period`: Payment period in blocks

**Returns**: `(ok invoice-id)` on success

---

#### pay-invoice
```clarity
(define-public (pay-invoice (invoice-id uint)))
```
Pays an invoice with automatic late penalty calculation.

**Authorization**: Invoice debtor only
**Parameters**:
- `invoice-id`: ID of the invoice to pay

**Returns**: `(ok {invoice-id, amount-paid, penalty-applied, days-late})`

---

#### mark-invoice-paid
```clarity
(define-public (mark-invoice-paid (invoice-id uint) (amount-paid uint)))
```
Marks an invoice as paid (for external/off-chain payments).

**Authorization**: Invoice creditor only
**Parameters**:
- `invoice-id`: ID of the invoice
- `amount-paid`: Amount that was paid

**Returns**: `(ok true)` on success

---

#### deactivate-payment-terms
```clarity
(define-public (deactivate-payment-terms (customer principal)))
```
Deactivates payment terms for a customer.

**Authorization**: Contract owner only
**Parameters**:
- `customer`: Principal address of the customer

**Returns**: `(ok true)` on success

---

### Read-Only Functions

#### get-credit-score
```clarity
(define-read-only (get-credit-score (customer principal)))
```
Retrieves a customer's credit score.

**Returns**: `(ok uint)` - credit score or 0 if not set

---

#### get-invoice
```clarity
(define-read-only (get-invoice (invoice-id uint)))
```
Retrieves complete invoice details.

**Returns**: `(ok (optional invoice-data))`

---

#### get-payment-terms
```clarity
(define-read-only (get-payment-terms (customer principal)))
```
Retrieves payment terms for a customer.

**Returns**: `(ok (optional payment-terms))`

---

#### calculate-payment-amount
```clarity
(define-read-only (calculate-payment-amount (invoice-id uint)))
```
Calculates the current payment amount including any penalties.

**Returns**: `(ok {base-amount, discounted-amount, penalty, total-amount, days-late})`

---

#### get-discount-rate
```clarity
(define-read-only (get-discount-rate (credit-score uint)))
```
Returns the discount rate for a given credit score.

**Returns**: `(ok uint)` - discount rate in basis points

---

#### is-invoice-overdue
```clarity
(define-read-only (is-invoice-overdue (invoice-id uint)))
```
Checks if an invoice is overdue.

**Returns**: `(ok bool)`

---

#### get-invoice-nonce
```clarity
(define-read-only (get-invoice-nonce))
```
Returns the current invoice counter.

**Returns**: `(ok uint)`

---

## Deployment Guide

### Local Development (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy the contract:
```clarity
::deploy .SmartTerms
```

3. Interact with the contract using the console commands above.

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

3. Verify deployment:
```bash
clarinet deployments check --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Review and audit the contract thoroughly

3. Deploy to mainnet:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

4. Verify the deployment on the Stacks Explorer

## Security Notes

### Access Control

- **Owner-Only Functions**: Credit score management, payment terms configuration, and term deactivation are restricted to the contract owner
- **Creditor Functions**: Only invoice creditors can mark invoices as paid externally
- **Debtor Functions**: Only invoice debtors can pay their invoices
- **Immutable Owner**: The contract owner is set at deployment and cannot be changed

### Payment Security

- **No Duplicate Payments**: Invoices cannot be paid twice; the contract checks paid status before processing
- **Penalty Caps**: Late payment penalties are capped at 20% to prevent excessive charges
- **Amount Validation**: All amounts are validated to be greater than zero

### Data Integrity

- **Read-Only Queries**: All data queries are read-only and cannot modify state
- **Credit Score Bounds**: Credit scores are validated to be within 0-1000 range
- **Payment Period Validation**: Payment periods must be greater than zero

### Known Limitations

- **No Token Transfers**: Current implementation does not include actual STX token transfers; payment tracking is record-keeping only
- **Block-Based Time**: Uses block height for time calculations; actual time may vary based on block production
- **No Dispute Resolution**: Contract does not include built-in dispute or reversal mechanisms
- **Fixed Penalty Rates**: Penalty rates are hardcoded and cannot be customized per customer
- **No Partial Payments**: Invoices must be paid in full; partial payments are not supported

### Best Practices

1. **Credit Score Management**: Regularly update customer credit scores to reflect current creditworthiness
2. **Payment Period Selection**: Choose payment periods appropriate for block time (approximately 10 minutes per block on Stacks)
3. **Amount Precision**: Use consistent units for all amounts (micro-STX recommended for STX-based implementations)
4. **Testing**: Thoroughly test all scenarios including late payments and edge cases before mainnet deployment
5. **Monitoring**: Monitor invoice status and overdue invoices regularly
6. **Integration**: When integrating token transfers, ensure proper authorization and error handling

## License

This project is provided as-is for educational and commercial use. Review and audit thoroughly before production deployment.

## Contributing

Contributions are welcome. Please ensure all changes include appropriate tests and documentation.

## Support

For issues, questions, or contributions, please open an issue in the repository.

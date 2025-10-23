# Subscription Payment Escrow with Recurring Billing

This smart contract provides a **secure and automated subscription payment system** powered by blockchain escrow. It enables recurring billing between subscribers and service providers, ensuring transparency, accountability, and protection for both parties through on-chain validation and fund management.

## Overview

The contract allows users to create, activate, pause, and cancel subscriptions that automatically handle recurring payments. Each payment is processed through an escrow system, ensuring that funds are securely transferred from subscribers to providers while the platform collects a small configurable fee.

The system is designed to handle multiple billing cycles (monthly, quarterly, or annual) and supports auto-renewal options, making it suitable for streaming platforms, SaaS providers, content creators, and other recurring payment services.

## Key Features

* **Secure Recurring Payments:** Automates recurring billing using on-chain escrow transfers.
* **Subscription Management:** Subscribers can activate, pause, resume, or cancel their subscriptions anytime.
* **Multiple Billing Cycles:** Supports monthly, quarterly, and annual billing frequencies.
* **Fee Transparency:** Built-in service fee structure for the platform administrator.
* **Escrow-Based Protection:** Funds are held securely and only released after successful payment validation.
* **Admin Controls:** Platform administrators can suspend or resume the entire service when necessary.

## Core Functions

### Public Functions

* `create-subscription` — Creates a new subscription between a subscriber and provider.
* `activate-subscription` — Activates a pending subscription.
* `process-subscription-payment` — Executes a payment for an active subscription when the next billing block is reached.
* `pause-subscription` — Temporarily pauses an active subscription.
* `resume-subscription` — Resumes a previously paused subscription.
* `cancel-subscription` — Cancels an active subscription and prevents future billing.

### Admin Functions

* `suspend-service` — Temporarily halts all contract operations for maintenance or emergency situations.
* `resume-service` — Reactivates all suspended operations.

### Read-Only Functions

* `get-subscription` — Retrieves details of a specific subscription.
* `get-payment-history` — Returns historical payment data for a subscription.
* `get-service-stats` — Provides an overview of total subscriptions, collected fees, and system status.

## Security & Validation

* Ensures only authorized subscribers and admins can perform critical actions.
* Prevents invalid billing cycles or payment parameters.
* Includes balance verification and failure tracking for incomplete transactions.
* Suspends all operations safely when the service is under review or maintenance.

## Error Handling

| Code | Description                 |
| ---- | --------------------------- |
| 400  | Admin-only access required  |
| 401  | Unauthorized subscriber     |
| 402  | Subscription not found      |
| 403  | Insufficient balance        |
| 404  | Invalid amount              |
| 405  | Subscription already active |
| 406  | Subscription inactive       |
| 407  | Invalid billing cycle       |
| 408  | Payment failed              |
| 409  | Subscription cancelled      |
| 410  | Subscription paused         |
| 411  | Service suspended           |
| 412  | Invalid description         |

## Summary

The **Subscription Payment Escrow with Recurring Billing** contract provides a **trustless, automated, and secure framework** for managing recurring digital payments. It’s an ideal blockchain-based solution for businesses seeking to offer subscription-based services with built-in transparency, efficiency, and control.

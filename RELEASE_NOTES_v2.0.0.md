# Payly v2.0.0

First production release. Includes everything from 1.0.2 and 1.0.3.

## Highlights
- Name shown when you type a Payly UPI ID or number; names from scanned QR codes are remembered for other apps' IDs.
- Cashback is added to your wallet. Money requests appear in History for both people.
- Chat notifications; chat no longer gets stuck on "unavailable".
- Mark as read works from the Android notification (receiver now registered) and in Alerts.

## Fixes
- Logging out no longer shows an error.
- **Loan repayment** works: pay your EMI or any amount, see repaid and outstanding, and the loan closes when fully repaid.
- Mark as read on the notification now works in the release app.

## Install / update
1. Install `payly.apk` over any 1.0.x version (same signing key, data is kept).
2. **Admins:** publish the updated `firestore.rules` in the Firebase console.

**Full changelog:** `CHANGELOG.md`

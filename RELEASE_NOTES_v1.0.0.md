# Payly v1.0.0

First public release of **Payly**, a UPI-style payments app built with Flutter and Firebase.

## Highlights
- **Swipe to pay** - review the amount, sender and receiver, then swipe to confirm.
- **Wallet payments** between Payly users (`number@kjk`), protected by a UPI PIN.
- **Pay any UPI ID** through your own UPI app. Payly records the result, or keeps the payment as *Pending* until you confirm it.
- **Scan & pay** any UPI QR, share your own QR as an image.
- **Budget tracker** - monthly budget, category limits, safe-to-spend per day, 6-month history.
- **Real-time chat** and payments in one place; group expense splitter.
- **Cashback** - random ₹1 - ₹15 on wallet payments of ₹10 or more.
- **Light / dark mode**, floating navigation bar, heads-up notifications.
- **One device per account**, optional fingerprint / face lock.

## Install
1. Download `payly.apk` from the assets below.
2. Allow "Install unknown apps" for your browser or file manager.
3. Open the APK and install. (Uninstall any older test build first: it was signed with a different key.)

## Setup for your own Firebase project
1. Create a Firebase project, enable **Email/Password** auth and **Cloud Firestore**.
2. Publish `firestore.rules` from this repo.
3. Put your `google-services.json` in `android/app/` (see `google-services.json.example`).
4. Admin site: copy `website/.env.example` to `website/.env`, fill in your Firebase web config, then `npm install && npm run dev` (or deploy to Vercel with the same variables).

## Good to know
- Wallet balance is controlled by admins only; cashback is recorded as rewards, not added to the balance.
- Service payments (recharge, bills, tickets) are simulated; no real operator is charged.
- Payments made in other UPI apps depend on that app reporting a result; otherwise you confirm manually.

**Full changelog:** see `CHANGELOG.md`.

# Changelog

All notable changes to Payly. Format based on [Keep a Changelog](https://keepachangelog.com), versions follow [SemVer](https://semver.org).

## [3.1.0] - 2026-12-25

### Added
- **Real-time chat is on by default.** The app connects to the hosted chat server (`https://payly-tegt.onrender.com`), kept awake by a cron job on `/health`. Build with `--dart-define=CHAT_URL=...` to use another server.
- Chat server: clear start-up messages when `FIREBASE_SERVICE_ACCOUNT` is empty or not valid JSON, `.env.example`, and `npm run dev`.

### Fixed
- **The first message in a new chat** failed with "That action isn't allowed right now". The security rules refuse an update to a chat that does not exist yet as `permission-denied` (not `not-found`), so the chat was never created. Both cases now create the chat.
- The chat server stores `participants` in sorted order, like the app.

### Upgrade notes
- Install over 3.0.0 (same signing key, data is kept). No rules to publish.
- Redeploy `chat-server/` on Render to pick up the server changes (optional).

## [3.0.0] - 2026-12-23

### Added
- **Real-time chat server** (Socket.IO, `chat-server/`): instant delivery, typing and online status. Firestore stays the store and the fallback, so chat keeps working if the server is off.
- **UPI app picker:** choose PhonePe, Paytm, Navi, Google Pay or BHIM from the apps installed on the phone; Payly opens that app directly and reads the results apps send in separate fields.
- **Try without amount:** if an app declines a payment started with the amount filled in (PhonePe's "declined for security reasons"), reopen it with only the payee and copy the amount.
- **Support Payly:** star the repo on GitHub and sponsor the developer by UPI (Profile).
- Admin-side: nothing to publish except the updated `firestore.rules`.

### Fixed
- **Chat replies refused** ("That action isn't allowed right now") for the person who did not start the chat.
- UPI links: spaces are `%20` (not `+`), the note is cut to 50 characters, person-to-person payments carry no invented reference, merchant QR parameters (`mc`, `tr`, `sign`) are kept.
- Chat no longer replaces the conversation with an error screen when the connection drops; it reconnects by itself.

### Upgrade notes
- Install over 2.0.x (same signing key, data is kept).
- Publish the updated `firestore.rules` (chat participants may be in any order).
- Optional: host `chat-server/` and build with `--dart-define=CHAT_URL=...` for instant chat.

## [2.0.0] - 2026-12-22

Production release. Rolls up 1.0.2 and 1.0.3 and fixes the remaining issues.

### Fixed
- **Log out** no longer shows "Something went wrong". The signed-in screens are closed before the session ends, so nothing touches a signed-out account.
- **Mark as read on the Android notification** now works. The notification-button receiver was never registered in `AndroidManifest.xml`, so taps were ignored; it is now declared, and keep rules were added for release builds. Alerts also refreshes even while the notification shade is open.
- **Loan repayment** now works against your actual loan: *Pay EMI* or *Other amount* on each approved loan, with a progress bar, repaid and outstanding amounts; the loan closes when fully repaid. Previously repayment was a generic bill payment that never reduced the loan.
- Version shown in *About Payly* is now correct.

### Upgrade notes
- Publish the updated `firestore.rules` (cashback credit and loan repayment).
- Install over 1.0.x (same signing key, data is kept).

## [1.0.3] - 2026-12-22

### Fixed
- **Cashback** is now actually added to your wallet balance (before, it was only recorded in Rewards).
- **Money requests:** they now appear in History for both people (*You requested from* / *Requested by*, with Requested / Declined status). The Alerts list no longer flickers between Pay and Decline, and a request no longer re-notifies on every update.
- **Mark as read on the Android notification** now updates Alerts right away (including while the app is open), and payment, chat and budget notifications now appear in Alerts so they can be marked as read too.

### Upgrade notes
- Publish the updated `firestore.rules` (cashback credit). Without it, cashback is recorded but the balance is not credited.
- Cashback earned before this version was never credited and is not backfilled.

## [1.0.2] - 2026-12-22

### Added
- **Pay to UPI ID / mobile number:** the account holder's name is fetched and shown (with a verified tick) as soon as you type a full Payly ID, like scanning a QR does.
- **Chat:** you now get a notification when someone messages you.
- **Other UPI apps (e.g. `@ybl`):** names from QR codes you have scanned are remembered and shown when you type that ID later.

### Fixed
- **Alerts:** the per-item menu keeps its entry after reading and shows **Marked as read** instead of the option disappearing.
- **Chat:** the other person no longer gets stuck on "Chat is unavailable right now"; the message stream is stable, *Try again* reconnects, and the error code is shown if it still fails.

## [1.0.1] - 2026-12-22

### Added
- **Notifications:** mark as read (tap, per-item menu, or *Mark all as read*), swipe or menu to delete, *Clear all*, unread dot and badge count. The Android notification has a **Mark as read** button.
- **Budget alerts:** Payly notifies you once per month at 80% and 100% of your monthly budget, and when a category limit is crossed.
- **Admin website:** new sidebar layout and dashboard (7-day volume chart, top balances); user search, filters and sorting; per-user **Manage** panel (rename, put account on hold / re-enable, reset UPI PIN, make or remove admin); CSV export for users and transactions; notification templates.
- **Account hold:** admins can put an account on hold. It blocks payments only; receiving money and login still work.

### Fixed
- **Budget tracker** now saves on the phone first, so it works even offline or before the new rules are published, and syncs to the account when it can.
- **Admin website** could not load previously sent notifications (rules blocked admins from listing them) and then stayed on "Loading". The rules now allow it and the page shows a clear message if loading fails.
- Failed website loads (dashboard, transactions) now show a message instead of loading forever.

### Upgrade notes
- Publish the updated `firestore.rules` (admin read of notifications, account hold, budget settings).

## [1.0.0] - 2026-12-22

First release.

### Payments
- Phone-number + password sign up and login (stored in Firebase Auth as `<number>@kjk.com`); UPI ID is `<number>@kjk`.
- Wallet-to-wallet transfers between Payly users: atomic Firestore batch, 4-digit UPI PIN, Firestore rules enforce money conservation.
- **Swipe-to-pay** confirm screen (amount banner, from/to, details) for every payment.
- Pay any other UPI ID through the user's own UPI app; Payly waits for the app's result (native Android handler). Payments with no reported result are saved as **Pending** and can be settled later with an optional UTR.
- QR scan & pay (any standard `upi://pay` code), My QR with the Payly logo, share QR as an image.
- Receipts with animated tick, payment sound, haptics; share receipt as an image.
- Random cashback (₹1 - ₹15) on wallet payments of ₹10+, tracked under Offers & rewards.
- Money requests between users.
- Recharge & bills (mobile, DTH, electricity, gas, water, broadband, FASTag, loan), loans, insurance, mutual funds, travel - paid from the wallet (fulfilment is simulated).

### Social & money management
- **Budget tracker**: monthly budget with progress ring, safe-to-spend per day, per-category limits, 6-month chart, 80% / 100% warnings.
- Group expense splitter.
- Send Money screen with recent people and **real-time chat** (payment bubbles inline).
- Search with suggestions, quick chips, recent people and services.
- Transaction history with Sent / Received / Failed / Pending labels, detail screen, send again, history per person.

### Security & reliability
- Single active device per account (logging in elsewhere signs the old device out).
- Optional fingerprint / face app lock, offered after sign-up (never forced).
- Hash-chained, tamper-evident ledger; admin site can verify it.
- Friendly error messages everywhere (no raw database errors); offline banner and cached data; payments are saved locally first and sync later.

### Notifications
- Android heads-up notifications (payments received, requests, admin messages) with a high-priority channel.

### Look & feel
- Original violet design, light / dark / system theme, floating bottom bar, tonal 3D-tilt icons, branded loader, smooth page transitions.
- Profile: change name, choose a profile icon, share QR; Preferences and Security screens.

### Admin
- In-app admin panel and a React + Vite admin website (balances, notifications, payment history, ledger check). Admins are identified by `users/<uid>.role == 'admin'` or an `admins/<phone>` document.

### Tooling
- Release signing, Firestore rules tests on the emulator, UPI parser tests, `.gitignore` for secrets, `apk/` folder for builds.

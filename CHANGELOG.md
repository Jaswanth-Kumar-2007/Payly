# Changelog

All notable changes to Payly. Format based on [Keep a Changelog](https://keepachangelog.com), versions follow [SemVer](https://semver.org).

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

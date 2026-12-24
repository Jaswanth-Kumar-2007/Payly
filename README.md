<p align="center"><img src="docs/banner.svg" alt="Payly" width="100%"></p>

<p align="center">
  <a href="https://github.com/Jaswanth-Kumar-2007/Payly/releases/latest/download/payly.apk"><img src="https://img.shields.io/badge/Download-payly.apk-5B2EA6?style=for-the-badge&logo=android&logoColor=white" alt="Download APK"></a>
  <a href="https://github.com/Jaswanth-Kumar-2007/Payly/releases/latest"><img src="https://img.shields.io/github/v/release/Jaswanth-Kumar-2007/Payly?style=for-the-badge&color=3F1D7A" alt="Latest release"></a>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Firebase-FFCA28?logo=firebase&logoColor=black" alt="Firebase">
  <img src="https://img.shields.io/badge/React-20232A?logo=react&logoColor=61DAFB" alt="React">
  <img src="https://img.shields.io/badge/Vite-646CFF?logo=vite&logoColor=white" alt="Vite">
  <img src="https://img.shields.io/badge/Kotlin-7F52FF?logo=kotlin&logoColor=white" alt="Kotlin">
  <img src="https://img.shields.io/badge/Socket.IO-010101?logo=socketdotio&logoColor=white" alt="Socket.IO">
  <img src="https://img.shields.io/badge/Node.js-339933?logo=nodedotjs&logoColor=white" alt="Node.js">
</p>

# Payly

A UPI-style payments app (Flutter + Firebase) with an admin website (React + Vite). *Powered by KJK.*

## Download

**[Download the latest APK](https://github.com/Jaswanth-Kumar-2007/Payly/releases/latest/download/payly.apk)** (Android 6.0+).
All versions and release notes: [Releases](https://github.com/Jaswanth-Kumar-2007/Payly/releases).
Allow *Install unknown apps* for your browser or file manager, then open the file.

## Features

| | |
|---|---|
| **Wallet payments** | Pay other Payly users (`number@kjk`) with a 4-digit UPI PIN. Atomic, rule-checked transfers. |
| **Swipe to pay** | Review amount, sender and receiver, then swipe to confirm. |
| **Scan & pay** | Any standard UPI QR. Share your own QR as an image. |
| **Other UPI apps** | Pick PhonePe, Paytm, Navi, Google Pay, BHIM ... from the apps on your phone; Payly opens that app directly, records the result or keeps it *Pending* until you confirm. |
| **Budget tracker** | Monthly budget, category limits, safe-to-spend per day, 6-month chart. |
| **Chat** | Real-time chat over Socket.IO (instant delivery, typing, online status) with payment bubbles; falls back to Firestore if the chat server is off. Group expense splitter. |
| **Rewards** | Random cashback on wallet payments of ₹10+. |
| **Security** | One device per account, optional fingerprint/face lock, tamper-evident ledger. |
| **Look** | Light / dark / system theme, floating nav, heads-up notifications. |
| **Admin** | In-app admin panel and a React admin website (balances, notifications, ledger check). |

<!-- Screenshots: add images to docs/screenshots/ then uncomment.
## Screenshots

<p>
  <img src="docs/screenshots/home.png" width="23%">
  <img src="docs/screenshots/pay.png" width="23%">
  <img src="docs/screenshots/budget.png" width="23%">
  <img src="docs/screenshots/chat.png" width="23%">
</p>
-->

## Project layout

```
lib/         Flutter app (screens, services, theme, chat_socket.dart)
chat-server/ Node.js + Socket.IO real-time chat server (Firebase sign-in, stores messages in Firestore)
android/     Android project (Kotlin handler for UPI app results)
website/     React + Vite admin console
firestore.rules   Firestore security rules (tested on the emulator)
docs/        Banner, logo, screenshots
```

---

## 1. Firebase setup (once)
1. Authentication → Sign-in method → enable **Email/Password**.
2. Firestore Database → create database → Rules tab → paste `firestore.rules` → **Publish**.
3. Put `google-services.json` in `android/app/`.

## 2. Admin setup (step by step)
1. Install the app and **Sign up** with the number you want as admin.
2. Firebase console → Firestore → collection **users** → open *your user document* (its ID is your login uid; the `upiId` field shows `yournumber@kjk`).
3. Click **Add field** → name `role`, type string, value `admin` → Save.
   (Alternative: create a top-level collection `admins` with a document whose ID is your 10-digit number.)
4. In the app: fully close and reopen, log in → Profile → **Admin panel**. The website works with the same login.

Users can never set their own `role` (the rules block it); only you can in the console.

Add money: Admin panel / website → Users → pick user → **Add money**.
(Manual alternative: Firestore → `wallets/<uid>` → `balance` is in **paise**, ₹500 = 50000.)

## 3. Website (Vite + React) → Vercel
```
cd website
npm install
npm run dev        # local test at http://localhost:5173
npm run build      # production build in website/dist
```
Deploy: push the repo to GitHub → Vercel → **Add New Project** → import it → set **Root Directory** to `website`
(Framework: Vite is auto-detected). Optional env vars (see `website/.env.example`): `VITE_FIREBASE_*`.
After deploy: Firebase console → Authentication → Settings → **Authorized domains** → add your `*.vercel.app` domain.

## Real-time chat server (Socket.IO)
Chat messages are pushed instantly through a small Node server in `chat-server/`. Firestore stays the store and the fallback:
if the server is off or asleep, the app writes messages to Firestore directly, so nothing is lost.

```mermaid
sequenceDiagram
  participant A as Your phone
  participant S as Chat server (Socket.IO)
  participant F as Firestore
  participant B as Friend's phone
  A->>S: connect with Firebase ID token
  S->>S: verify token
  A->>S: send {to, text}
  S->>F: save message (Admin SDK)
  S-->>B: message (instant)
  S-->>A: ack + echo
  B->>S: typing / online status events
  Note over A,F: Server unreachable: the app writes to Firestore, the friend's Firestore listener shows it
```

1. Run it: `cd chat-server && npm install && FIREBASE_SERVICE_ACCOUNT='<service account JSON or base64>' npm start`
   (Firebase console > Project settings > Service accounts > Generate new private key. Never commit that file.)
2. Free hosting: Render (`chat-server/render.yaml`), Railway or Fly.io. Health check: `/health`. Set `FIREBASE_SERVICE_ACCOUNT` (JSON or base64) in the host's environment; see `chat-server/.env.example`. A free instance sleeps when idle, so keep it awake with a free cron job (for example cron-job.org) that opens `/health` every 10 minutes. Without it, the first message after a long pause may go through Firestore instead.
3. The app uses the official server `https://payly-tegt.onrender.com` by default. To use your own, build with: `flutter build apk --release --dart-define=CHAT_URL=https://your-chat-server.onrender.com`
4. Local test without Firebase: `cd chat-server && npm test` (runs the server in a dev mode and checks delivery, typing, online status and bad tokens).

## 4. Release build of the app
1. Create a keystore (keep it safe, never commit it):
   `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. Create `android/key.properties`:
   ```
   storeFile=../upload-keystore.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```
3. Add the **release** SHA-1/SHA-256 (`keytool -list -v -keystore upload-keystore.jks`) in Firebase → Project settings → your Android app, re-download `google-services.json`.
4. `flutter build appbundle --release` (Play Store) or `flutter build apk --release`.

## 5. Security model
- Rules stop users from changing their own balance; only a balanced transfer (sender −X, receiver +X) or an admin can.
- Every outgoing payment stores a SHA-256 hash chained to the previous one (tamper-evident ledger, like blocks in a blockchain).
  The website's **Ledger check** tab verifies it. This is not a cryptocurrency and does not replace the rules above.
- App lock (fingerprint/face/phone PIN) + 4-digit UPI PIN for every payment.
- For stronger production security consider: Firebase App Check, moving transfers into Cloud Functions (needs the Blaze plan), and real SMS/phone verification.

## 6. Going further (real services)
Recharge, bills, tickets, loans, insurance and funds are currently paid from the Payly wallet and recorded with a receipt, but
fulfilment is simulated. To make them real, integrate a licensed provider/aggregator API (BBPS, recharge APIs, etc.).
Payments to non-`@kjk` UPI IDs already use the user's own UPI app (real money).

---

## Repository hygiene / secrets

Never committed (see `.gitignore`): `android/app/google-services.json`, `android/key.properties`, keystores (`*.jks`), `website/.env`.
Templates are provided: `android/app/google-services.json.example`, `website/.env.example`.
After cloning, add your own `google-services.json` and `website/.env` (or Vercel environment variables).
The `apk/` folder is where release APKs are kept.

## Payments to other UPI apps

Payly lists the UPI apps installed on the phone (PhonePe, Paytm, Navi, Google Pay, BHIM ...), opens the one you tap directly (no system chooser, which can lose the result) and waits for its result. Apps that return a status
(`SUCCESS`/`FAILURE`) are recorded automatically. Some apps (PhonePe often) return nothing:
the payment is saved first as **Pending**, the user is asked to confirm, and a pending payment can be
resolved later from the transaction detail screen (with an optional UTR).
Links follow the NPCI format: values are percent-encoded (`%20`, never `+`), the note is cut to 50 characters, a person-to-person payment carries no invented reference, and merchant QR codes are passed on exactly as scanned (`mc`, `tr`, `sign` ...). Some apps limit payments started by other apps; if one refuses, try another from the picker. Payly cannot see payments
made inside other apps on its own; there is no public API for that.

## Cashback

Wallet payments of ₹10 or more earn a random cashback (₹1–₹15). It is stored in `users/<uid>/rewards`
(one record per payment) and shown under Offers & rewards. It does not change the wallet balance
(only admins can do that); an admin can credit it from the admin panel/site.

## Disclaimer

Payly is a **general-purpose, open-source project made for learning and demonstration**. It is **not for real payment use**: it is not a bank or a licensed payment service, and the wallet balance is managed by the Payly admin and is not real money. Payments to other UPI IDs are handed to your own UPI app and are between you and that app.

Use it only for lawful purposes and obey every law that applies to you. Do not use it for fraud, scams, money laundering or any other illegal activity. Any misuse or illegal use of this app is not related to, and is not the responsibility of, the maker, Jaswanth Kumar. You use it at your own risk.

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Jaswanth Kumar. The license text is also in the app under **Profile → About Payly**.

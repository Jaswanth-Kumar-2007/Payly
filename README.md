# Payly (Flutter app + React admin website)

Powered by KJK. Login = mobile number + password (stored in Firebase as `number@kjk.com`).
UPI ID = `number@kjk`. Wallet balance is controlled by admins only.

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

Payly hands the payment to the user's UPI app and waits for its result. Apps that return a status
(`SUCCESS`/`FAILURE`) are recorded automatically. Some apps (PhonePe often) return nothing:
the payment is saved first as **Pending**, the user is asked to confirm, and a pending payment can be
resolved later from the transaction detail screen (with an optional UTR). Payly cannot see payments
made inside other apps on its own; there is no public API for that.

## Cashback

Wallet payments of ₹10 or more earn a random cashback (₹1–₹15). It is stored in `users/<uid>/rewards`
(one record per payment) and shown under Offers & rewards. It does not change the wallet balance
(only admins can do that); an admin can credit it from the admin panel/site.

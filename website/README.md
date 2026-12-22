# Payly Admin Console (website)

React + Vite admin site for the Payly payments app. Admins sign in with their Payly phone number and password to:

- view and search users, and add or remove wallet balance (every change is logged as a transfer),
- send notifications to everyone or a single user,
- browse the full payment history and verify the tamper-evident ledger (hash chain).

Access is enforced by Firestore security rules (`../firestore.rules`), not by the site itself.

**Stack:** React, Vite, Firebase Auth + Firestore. **Deploy:** Vercel (`vercel.json` included).

```
cp .env.example .env     # fill in your Firebase web config
npm install
npm run dev              # local
npm run build            # production build in dist/
```

On Vercel, add the same `VITE_FIREBASE_*` variables under Settings -> Environment Variables.

# Payly v3.0.0

## Highlights
- **Pay with the UPI app you choose:** a picker lists PhonePe, Paytm, Navi, Google Pay, BHIM and others installed on your phone. If an app declines a payment started from another app, use **Try without amount**.
- **Real-time chat:** instant messages, typing and online status (needs the optional chat server; chat works through Firestore without it).
- **Support Payly:** star the repo and sponsor the developer from Profile.

## Fixes
- Replying in a chat that someone else started no longer fails with "That action isn't allowed right now".
- Cleaner UPI links for every app (spaces, notes, merchant QR codes).
- Chat reconnects by itself instead of showing an error screen.

## Install / update
1. Install `payly.apk` over any 2.x version (same signing key, data is kept).
2. **Admins:** publish the updated `firestore.rules` in the Firebase console.

**Full changelog:** `CHANGELOG.md`

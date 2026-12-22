# Payly v1.0.1

Bug fixes and polish on top of v1.0.0.

## What's new
- **Notifications you can manage:** mark as read, delete, clear all. The Android notification now has a **Mark as read** button.
- **Budget alerts:** get notified at 80% and 100% of your monthly budget, and when a category limit is crossed.
- **Admin website redesign:** sidebar layout, dashboard chart, better user search and filters, and a **Manage** panel per user (rename, put on hold, reset PIN, make admin). CSV export for users and transactions.

## Fixes
- Budget tracker now saves reliably (stored on the phone, synced to your account).
- Admin website now loads previously sent notifications and shows clear messages when something can't load.

## Install / update
1. Download `payly.apk` from the assets below and install it over v1.0.0 (same signing key, your data is kept).
2. **Admins:** publish the updated `firestore.rules` from the repo in the Firebase console.

**Full changelog:** `CHANGELOG.md`

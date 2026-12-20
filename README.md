# Quick Walkie Talkie

Standalone Apple Watch walkie-talkie (watchOS 10+) plus a lightweight realtime backend.

- Watch-only app: `WKWatchOnly = true`, no iPhone companion required
- Display name: **Quick Walkie Talkie**
- App Store bundle ID: `com.rushilchopra.quickwalkietalkie`
- Watch app bundle ID: `com.rushilchopra.quickwalkietalkie.watchkitapp`
- Apple Developer Team ID: `SG4YJW2K5Z`
- App Store Connect Apple ID: `6849696694`
- Free App Store distribution
- Hold-to-talk live relay, offline clip + push fallback, Echo Test, Sign in with Apple, phone OTP, invites with explicit Accept

This repository is a native watchOS app and Node backend. It is not a web app.

## Repository layout

```
QuickWalkieTalkie/              watchOS SwiftUI app
QuickWalkieTalkie.xcodeproj     ready-to-open Xcode project
project.yml                     XcodeGen spec
scripts/generate_project.sh     regenerates icons + Xcode project
server/                         TypeScript backend
render.yaml                     Render Blueprint
```

## Backend

Requires Node.js 22+.

```bash
cd server
cp .env.example .env
npm install
npm test
npm run dev
```

The server listens on `0.0.0.0:$PORT` (default `8787`).

Useful URLs after deploy:

- Health: `/health`
- Privacy Policy: `/privacy`
- Support: `/support`

### Dev OTP mode

If Twilio credentials are unset, or `DEV_OTP=1`, the API logs the 6-digit code and returns `devCode` so you can test the Watch UI immediately.

Production SMS needs:

- `TWILIO_ACCOUNT_SID`
- `TWILIO_AUTH_TOKEN`
- `TWILIO_FROM_NUMBER`

APNs is optional in development and no-ops when unset. For wrist notifications set `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_TOPIC` (defaults to `com.rushilchopra.quickwalkietalkie.watchkitapp`), and `APNS_KEY_P8`. Sign in with Apple accepts both the App Store container ID and the Watch app ID.

### Deploy to Render

1. Push this repo to GitHub/GitLab/Bitbucket.
2. In Render, create a new Blueprint and point it at the repo. `render.yaml` provisions a free Node web service. SQLite and voice clips live under `/tmp`, which is ephemeral: a restart, redeploy, or free-tier spin-down clears accounts and stored clips.
3. Fill the `sync: false` secrets (Twilio, APNs, optional App Review phone/OTP).
4. After the first deploy, copy the `https://<service>.onrender.com` URL.
5. Put that URL in `QuickWalkieTalkie/Config.swift` as `productionAPIBaseURL`.
6. Use these App Store Connect URLs:
   - Privacy Policy URL: `https://<service>.onrender.com/privacy`
   - Support URL: `https://<service>.onrender.com/support`

The Blueprint uses Render’s free web service plan. Free services spin down after inactivity, and `/tmp` is not persistent storage.

Replace `support@quickwalkietalkie.app` on the Support page with your real support inbox before submission.

## Open the Watch app in Xcode

1. On a Mac, open `QuickWalkieTalkie.xcodeproj`.
2. Run the **QuickWalkieTalkie Watch App** scheme on an Apple Watch Simulator or a paired physical Apple Watch.
3. Confirm automatic signing and Team `SG4YJW2K5Z`. The Watch target uses `com.rushilchopra.quickwalkietalkie.watchkitapp`. The zero-code iOS container `QuickWalkieTalkie` uses `com.rushilchopra.quickwalkietalkie`.
4. Enable **Sign in with Apple** and **Push Notifications** for the Watch App ID in the Apple Developer portal. Register the container App ID as well.
5. Archive for App Store Connect with the **QuickWalkieTalkieAppStore** scheme and destination `generic/platform=iOS`. The container embeds the Watch app and still publishes as a Watch-only app.

To regenerate the project:

```bash
./scripts/generate_project.sh
```

If XcodeGen is installed, the script uses `project.yml`. Otherwise it writes `QuickWalkieTalkie.xcodeproj` directly.

### Point the Watch at your backend

- Simulator default: `http://127.0.0.1:8787`
- Device / App Store: `productionAPIBaseURL` defaults to `https://quick-walkie-talkie.onrender.com`
- Optional override: launch with `QWT_API_BASE_URL`

`Info.plist` allows local networking for Simulator and LAN development. App Store builds should talk to HTTPS only.

## Using the app

1. Sign in with Apple, or sign in with a phone number and the 6-digit code.
2. If you used Apple, link a phone number in Settings so friends can find you.
3. Tap **+**, pick a Watch contact or type a number, and send an invite.
4. The recipient must **Accept** before any audio can flow. Incoming invites stay on the talk screen with Accept and Decline.
5. Swipe the recent-contact circles, or turn the Digital Crown, to pick who to talk to. Echo Test stays in that row.
6. Hold the large button to talk. Release to send. The row reorders by who you talked to most recently.
7. Open **Settings** for Contacts (Remove / Block), Invites, Sign Out, and Delete Account.

## App Store checklist

- [ ] Apple Developer App IDs `com.rushilchopra.quickwalkietalkie` and `com.rushilchopra.quickwalkietalkie.watchkitapp`, Team `SG4YJW2K5Z`, App Store Connect Apple ID `6849696694`
- [ ] Sign in with Apple capability
- [ ] Push Notifications capability; set `aps-environment` to `production` in `QuickWalkieTalkie.entitlements` before Archive
- [ ] Microphone and Contacts usage strings already in `Info.plist`
- [ ] `PrivacyInfo.xcprivacy` included
- [ ] 1024×1024 Watch marketing icon in `Assets.xcassets/AppIcon.appiconset`
- [ ] Backend deployed at `https://quick-walkie-talkie.onrender.com`
- [ ] Privacy Policy URL: `https://<your-render-host>/privacy`
- [ ] Support URL: `https://<your-render-host>/support`
- [ ] App Store Connect: new **watchOS** app, no iOS companion
- [ ] Price: Free
- [ ] Review notes: Sign in with Apple works on Watch; phone OTP uses SMS. For review, set `REVIEW_PHONE` and `REVIEW_OTP` on the server and put those credentials in App Review notes
- [ ] Account deletion is in Settings (Guideline 5.1.1(v))
- [ ] Remove / Block controls are on contacts
- [ ] Archive scheme `QuickWalkieTalkieAppStore` for `generic/platform=iOS`, then export with `method` `app-store-connect`. Automatic signing is enabled for Team `SG4YJW2K5Z`.

## Tests

```bash
cd server
npm test
npm run typecheck
```

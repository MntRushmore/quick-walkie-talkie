# Quick Walkie Talkie

Hold-to-talk walkie-talkie for **iPhone, iPad, Apple Watch, and Android**, powered by the same `$0/mo` Render backend at `https://quick-walkie-talkie.onrender.com`.

- Universal Apple app: iOS/iPadOS 17+ (`com.rushilchopra.quickwalkietalkie`) embedding the Watch app
- Apple Watch app: watchOS 10+ (`com.rushilchopra.quickwalkietalkie.watchkitapp`), companion or standalone
- Native Android app: Kotlin + Jetpack Compose, minSdk 26 / targetSdk 35
- Display name: **Quick Walkie Talkie**
- Apple Developer Team ID: `SG4YJW2K5Z`
- App Store Connect Apple ID: `6849696694`
- Hold-to-talk live relay, offline M4A/AAC clip + push fallback, Sign in with Apple, Google sign-in, phone OTP, invites with explicit Accept

## Repository layout

```
iOS/                            iPhone + iPad SwiftUI app
QuickWalkieTalkie/              watchOS SwiftUI app
Shared/                         models, API client, auth, audio, realtime
QuickWalkieTalkie.xcodeproj     ready-to-open Xcode project
project.yml                     XcodeGen spec
android/                        native Android app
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

If Twilio credentials are unset, or `DEV_OTP=1`, the API logs the 6-digit code and returns `devCode` so you can test immediately.

In production without Twilio, `POST /auth/otp/request` returns `503` with `smsUnavailable: true` instead of claiming a code was sent. Real phone codes are sent by **Firebase Phone Authentication** in the iPhone and Android apps: the app verifies the SMS with Firebase, then posts the Firebase ID token to `POST /auth/firebase` (sign in) or `POST /auth/link-phone/firebase` (link a phone). The server verifies the token against `FIREBASE_PROJECT_ID`. The App Review demo number (`REVIEW_PHONE` / `REVIEW_OTP`, e.g. `+15550100100` / `424242`) always uses the fixed server code and never needs an SMS.

### Saved accounts, contacts, and conversations

Accounts, sessions, contacts, contact settings, invites, blocks, and conversation history are stored in a libsql database. Set `TURSO_DATABASE_URL` and `TURSO_AUTH_TOKEN` to a free Turso database so they survive restarts, redeploys, and free-tier spin-downs; without them the server uses a local SQLite file (`WALKIE_DB_PATH`). Clip audio is stored in the database too. Message history is kept with the account indefinitely; audio is kept for `CLIP_TTL_MS` (default 30 days) and only for the newest `CONVERSATION_AUDIO_CAP` clips per conversation (default 500). After audio is dropped, the history entry stays and playback returns `410`.

| Variable | Purpose |
| --- | --- |
| `TURSO_DATABASE_URL` | `libsql://...` URL of the Turso database (free, no card). |
| `TURSO_AUTH_TOKEN` | Turso database auth token. |
| `CLIP_TTL_MS` | How long clip audio is kept, in ms (default `2592000000`, 30 days). |
| `CONVERSATION_AUDIO_CAP` | Newest clips per conversation that keep audio (default `500`). |
| `FIREBASE_PROJECT_ID` | Firebase project id used to verify Firebase phone ID tokens. |
| `FCM_SERVICE_ACCOUNT_JSON` | Firebase service account JSON for Android push (FCM HTTP v1). |

Production SMS needs:

- `TWILIO_ACCOUNT_SID`
- `TWILIO_AUTH_TOKEN`
- `TWILIO_FROM_NUMBER`

APNs is optional in development and no-ops when unset. For Apple notifications set `APNS_KEY_ID`, `APNS_TEAM_ID`, and `APNS_KEY_P8`. The server sends `apns-topic` `com.rushilchopra.quickwalkietalkie` for iPhone/iPad tokens and `com.rushilchopra.quickwalkietalkie.watchkitapp` for Watch tokens. Sign in with Apple accepts both Apple bundle IDs. When a contact sends a walkie, the server pushes `"<Name> sent you a walkie-talkie message"` immediately.

Android push uses FCM HTTP v1 when `FCM_SERVICE_ACCOUNT_JSON` is set. If it is unset, Android registration still succeeds and the apps poll while open.

The iPhone/iPad Google iOS OAuth client ID is `351541500675-grqj6mpg2r25f3f4a0st7pmfe4rbm96o.apps.googleusercontent.com`, with reversed URL scheme `com.googleusercontent.apps.351541500675-grqj6mpg2r25f3f4a0st7pmfe4rbm96o` in `iOS/Info.plist`. The backend accepts that iOS audience by default. Android and web Google client IDs still need to be created and set as `GOOGLE_ANDROID_CLIENT_ID`, `GOOGLE_WEB_CLIENT_ID`, and `GOOGLE_CLIENT_IDS`. Build Android with `GOOGLE_WEB_CLIENT_ID` set to the Web client ID.

One account can register tokens for `ios`, `ipados`, `watchos`, and `android` at the same time.

### Deploy to Render

1. Push this repo to GitHub/GitLab/Bitbucket.
2. In Render, create a new Blueprint and point it at the repo. `render.yaml` provisions a free Node web service. Set `TURSO_DATABASE_URL` and `TURSO_AUTH_TOKEN` so accounts, contacts, and conversations persist. Without them, SQLite and voice clips live under `/tmp`, which is ephemeral: a restart, redeploy, or free-tier spin-down clears accounts and stored clips.
3. Fill the `sync: false` secrets (Turso URL/token, APNs, optional Twilio, optional Firebase project id and FCM service account, optional App Review phone/OTP).
4. After the first deploy, copy the `https://<service>.onrender.com` URL.
5. Put that URL in `Shared/Config.swift` as `productionAPIBaseURL` and in the Android `API_BASE_URL` build field if it changes.
6. Use these App Store Connect URLs:
   - Privacy Policy URL: `https://<service>.onrender.com/privacy`
   - Support URL: `https://<service>.onrender.com/support`

The Blueprint uses Render’s free web service plan. Free services spin down after inactivity, and `/tmp` is not persistent storage.

Replace `support@quickwalkietalkie.app` on the Support page with your real support inbox before submission.

## Open the Apple apps in Xcode

1. On a Mac, open `QuickWalkieTalkie.xcodeproj`.
2. Run the **QuickWalkieTalkie** scheme on an iPhone or iPad Simulator, or **QuickWalkieTalkie Watch App** on a Watch Simulator.
3. Confirm automatic signing and Team `SG4YJW2K5Z`.
4. Enable **Sign in with Apple** and **Push Notifications** for both App IDs.
5. Archive for App Store Connect with the **QuickWalkieTalkieAppStore** scheme and destination `generic/platform=iOS`. The universal iOS/iPadOS app embeds the Watch app.

The iPhone/iPad target links FirebaseAuth and FirebaseCore (Swift Package Manager, firebase-ios-sdk 13.3.0+). Add `iOS/GoogleService-Info.plist` from the Firebase console to enable Firebase phone verification; without it the app falls back to the server's SMS code endpoint. The Watch app does not include Firebase and uses the server code endpoint.

To regenerate the project:

```bash
./scripts/generate_project.sh
```

If XcodeGen is installed, the script uses `project.yml`. Otherwise it writes `QuickWalkieTalkie.xcodeproj` directly.

### Point the Apple apps at your backend

- Simulator default: `http://127.0.0.1:8787`
- Device / App Store: `productionAPIBaseURL` defaults to `https://quick-walkie-talkie.onrender.com`
- Optional override: launch with `QWT_API_BASE_URL`

## Android

```bash
cd android
./gradlew assembleDebug
```

The debug APK is `android/app/build/outputs/apk/debug/app-debug.apk`. The app talks to `https://quick-walkie-talkie.onrender.com` and works without `google-services.json`. Drop a Firebase config at `android/app/google-services.json` to enable FCM token registration and Firebase phone verification (SMS codes sent by Firebase).

GitHub Actions workflow `.github/workflows/android.yml` builds and uploads the debug APK on pushes to `main`.

## Using the app

1. Sign in with Apple or Google on Apple devices, Google or phone on Android, or a phone number and the 6-digit code on every platform.
2. If you used Apple or Google, link a phone number in Settings so friends can find you.
3. Tap **+**, pick a contact or type a number, and send an invite. On iPhone and iPad, Messages opens with the App Store link. On Android, the SMS composer opens with the Play Store and App Store links.
4. The recipient must **Accept** before any audio can flow.
5. Pick a recent contact and hold the large button to talk. Release to send.
6. Open History to replay missed walkies. Mute, nickname, or favorite a contact from the talk screen or Settings.
7. Open **Settings** for display name, sound, haptics, Contacts, Invites, Sign Out, and Delete Account.

App Review demo login, when configured on the server: `+15550100100` / `424242`.

## App Store checklist

- [ ] Apple Developer App IDs `com.rushilchopra.quickwalkietalkie` and `com.rushilchopra.quickwalkietalkie.watchkitapp`, Team `SG4YJW2K5Z`, App Store Connect Apple ID `6849696694`
- [ ] Sign in with Apple capability on `com.rushilchopra.quickwalkietalkie` and `com.rushilchopra.quickwalkietalkie.watchkitapp`
- [ ] Push Notifications capability. Release/TestFlight builds use `aps-environment` `production`
- [ ] Google OAuth client IDs if Google sign-in should appear as configured
- [ ] Microphone and Contacts usage strings already in both Info.plists
- [ ] `PrivacyInfo.xcprivacy` included
- [ ] iPhone, iPad, and Watch icons included
- [ ] Backend deployed at `https://quick-walkie-talkie.onrender.com`
- [ ] Privacy Policy URL: `https://<your-render-host>/privacy`
- [ ] Support URL: `https://<your-render-host>/support`
- [ ] App Store Connect: universal iOS app with embedded Watch app
- [ ] Price: Free
- [ ] Review notes: Sign in with Apple works on iPhone, iPad, and Watch; phone OTP uses SMS. For review, set `REVIEW_PHONE=+15550100100` and `REVIEW_OTP=424242` on the server and put those credentials in App Review notes
- [ ] Account deletion is in Settings (Guideline 5.1.1(v))
- [ ] Archive scheme `QuickWalkieTalkieAppStore` for `generic/platform=iOS`, then export with `method` `app-store-connect`

## Tests

```bash
cd server
npm test
npm run typecheck
```

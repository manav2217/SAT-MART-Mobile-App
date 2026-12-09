# SAT MART mobile app

The shopping app customers use on Android and iOS: browse, cart, checkout
(cash or Razorpay), orders, addresses and order notifications.

Flutter. All data comes from the SAT MART API (the `backend` repository)
through a Dart client generated from the API's own description. Supabase is
used for sign-in only (phone number and one-time code).

One build of the app shops at one store, chosen by `STORE_ID`.

## Run it

You need Flutter 3.50 or newer.

1. Copy `config/env.example.json` to `config/env.json` and fill it in. That
   file is not committed.

   | Setting | What it is |
   |---|---|
   | `API_URL` | Address of the API |
   | `STORE_ID` | The store this build shops at |
   | `SUPABASE_URL`, `SUPABASE_ANON_KEY` | The Supabase project used for sign-in. The publishable key, never the service key |
   | `STORE_NAME` | Shown before the store's details have loaded |
   | `APP_VERSION` | Sent with error reports |

2. Run:

   ```bash
   flutter run --dart-define-from-file=config/env.json
   ```

Push notifications need Firebase's `android/app/google-services.json` (and
`ios/Runner/GoogleService-Info.plist`). Without them the app runs and simply
gets no notifications. Neither file is committed.

### Against the API on this computer

Start the API (`docker compose up -d --build` in `backend`), create a shop
(see the backend README) and use, from the Android emulator:

```
"API_URL": "http://10.0.2.2:8000"
```

Debug builds allow plain http for this; release builds do not. Browsing and
the cart work like this. Signing in needs a real Supabase project whose tokens
the API is set to accept.

## Checks

```bash
flutter analyze
```

```bash
flutter test
```

```bash
(cd packages/sat_core && flutter test)
```

The app's data layer against a real running API, not a fake (it creates its
own shop, named `live-…`, in the local database):

```bash
LIVE_API_URL=http://localhost:8000 flutter test test/live_api_test.dart
```

CI runs everything except that live test, and also builds the Android and iOS
release apps (with a throwaway key and the example settings) to catch signing,
shrinking and manifest problems.

## Release builds

A release build is signed with the upload key and refuses to build without
it. Create the key once and keep the keystore and its password safe (lose
them and Play support has to reset the upload key):

```bash
keytool -genkeypair -v -keystore ~/satmart-upload.jks -alias upload \
  -keyalg RSA -keysize 2048 -validity 10000
```

Then create `android/key.properties` (git-ignored, never committed):

```properties
storeFile=/Users/you/satmart-upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

To try a release build on your own phone without the key, add
`--android-project-arg allowDebugSigning=true`. That build is signed with
the debug key: never share it.

Build what you publish obfuscated, with the debug symbols kept apart:

```bash
flutter build appbundle --release --obfuscate \
  --split-debug-info=symbols/$(git describe --tags --always) \
  --dart-define-from-file=config/env.json
```

(`flutter build ipa` takes the same flags.) Keep each version's `symbols/`
folder somewhere safe and out of git: without it, crash stack traces from
that version cannot be read (`flutter symbolize`).

## Publishing to the stores

### Before the first upload (cannot change later)

| | Android | iOS |
|---|---|---|
| Store id | `com.satmart.app` (`android/app/build.gradle.kts`) | `com.satmart.app` (Xcode > Runner > Signing & Capabilities) |
| Name under the icon | `SAT MART` (`AndroidManifest.xml`) | `Customer App` (`ios/Runner/Info.plist`, `CFBundleDisplayName`) |

Both stores use the same id. The iOS name is still the template's: decide it
before the first upload. An id cannot be changed once the app is in a store.
Firebase's iOS app must be registered with this bundle id
(`com.satmart.app`), and `GoogleService-Info.plist` downloaded for it.

### Each release

1. Raise `version:` in `pubspec.yaml`: `1.0.1+2` is version 1.0.1, build 2.
   The build number must go up for every upload to either store. Set
   `APP_VERSION` in `config/env.json` to match, so error reports name the version.
2. Tag the commit: `git tag v1.0.1 && git push origin v1.0.1`. The symbols
   folder below is named after the tag.
3. Build with the production `config/env.json` and the Firebase files in place
   (`android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`).

**Android (Google Play)**

```bash
flutter build appbundle --release --obfuscate \
  --split-debug-info=symbols/$(git describe --tags --always) \
  --dart-define-from-file=config/env.json
```

- Upload `build/app/outputs/bundle/release/app-release.aab` in Play Console >
  Testing > Internal testing first, try it on a phone, then promote it to Production.
- First time only: turn on **Play App Signing** (Play keeps the app signing
  key; your keystore is only the upload key), and fill in the store listing,
  content rating, the data safety form (phone number, name, addresses and
  order history are collected; payments go through Razorpay) and a privacy
  policy address.

**iOS (App Store)**

```bash
flutter build ipa --release --obfuscate \
  --split-debug-info=symbols/$(git describe --tags --always) \
  --dart-define-from-file=config/env.json
```

- Needs a Mac with Xcode and the Apple Developer team selected in Xcode >
  Runner > Signing & Capabilities, with Push Notifications enabled there.
- First time only: in Firebase, upload the APNs key (Apple Developer > Keys),
  or pushes never reach iPhones.
- Upload `build/ios/ipa/*.ipa` with Xcode's Organizer or the Transporter app,
  try it through TestFlight, then submit for review in App Store Connect
  (privacy details as for Play's data safety form).

4. Keep that version's `symbols/` folder (outside git) next to the tag name.
   Crash stack traces from the store are unreadable without it:

   ```bash
   flutter symbolize -i crash.txt -d symbols/v1.0.1/app.android-arm64.symbols
   ```

CI builds both release apps on every push with a throwaway key and the
example settings, so signing or shrinking problems show up there first; those
builds are not for the stores.

## When the API changes

The client in `packages/sat_core/lib/src/api/gen` is generated. Do not edit it.

1. Write out the API's description (see the web README, "When the API
   changes"), or use the copy at `web/openapi.json`.
2. In `packages/sat_core`, cut it down to what the app calls and regenerate:

   ```bash
   dart run tool/customer_spec.dart ../../../web/openapi.json
   ```

   ```bash
   dart run swagger_parser
   ```

3. Fix what no longer compiles, usually in `lib/src/api/mappers.dart`.

The API must stay backward compatible: phones keep old versions of the app
for months. Add fields and calls; do not rename or remove them.

## Layout

```
lib/                     the app: screens, widgets, cart, services
packages/sat_core/       shared code
  lib/src/api/gen/         generated API client
  lib/src/api/             client setup, API errors, mappers to screen models
  lib/src/models/          the models the screens are written against
  lib/src/                 theme, formatting, error wording, error reports
  openapi.json             the customer part of the API's description
  tool/customer_spec.dart  cuts the full description down to that part
```

Things worth knowing:

- **Money.** The API speaks paise. Screens show rupees, and totals shown
  before an order is placed are a preview; the API works out the real ones.
- **Stock.** The API tells how many are left only when few are. Otherwise the
  app knows "in stock" and the API checks the quantity when the order is placed.
- **Live updates.** No realtime connection. Open order screens ask again every
  20 seconds; the store's settings every 2 minutes; lists reload when the app
  comes back to the front. Notifications cover the rest.
- **Placing an order twice.** Each attempt carries a random key. A retry after
  a lost connection sends the same key and gets the same order back.

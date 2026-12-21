# SAT MART mobile app

The shopping app customers use on Android and iOS: browse, cart, checkout
(cash or Razorpay), orders, addresses and order notifications.

Flutter. All data comes from the SAT MART API (the `backend` repository)
through a Dart client generated from the API's own description. Supabase is
used for sign-in only (phone number and one-time code).

The app shops at the one shop the API runs (SAT MART); there is no shop to
choose.

How it fits with the API and the dashboard:
[ARCHITECTURE.md](https://github.com/manav2217/SAT-MART-Backend/blob/main/ARCHITECTURE.md).

## Run locally

You need Flutter 3.50 or newer.

1. Copy `config/env.example.json` to `config/env.json` and fill it in. That
   file is not committed.

   | Setting | What it is |
   |---|---|
   | `API_URL` | Address of the API |
   | `SUPABASE_URL`, `SUPABASE_ANON_KEY` | The Supabase project used for sign-in. The publishable key, never the service key |
   | `STORE_NAME` | Shown before the shop's details have loaded |
   | `APP_VERSION` | Sent with error reports |

2. Run:

   ```bash
   flutter run --dart-define-from-file=config/env.json
   ```

Push notifications need Firebase's `android/app/google-services.json` (and
`ios/Runner/GoogleService-Info.plist`). Without them the app runs and simply
gets no notifications. Neither file is committed.

### Against the API on this computer

Start the API (`docker compose up -d --build` in `backend`), set up the shop
(`setup-shop`, see the backend README) and use, from the Android emulator:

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

The app's data layer against a real running API, not a fake. **It empties the
local database's shop data** and sets the shop up again as "Live Mart", so
run `setup-shop` again afterwards if you want your own local data back:

```bash
LIVE_API_URL=http://localhost:8000 flutter test test/live_api_test.dart
```

CI runs everything except that live test, and also builds the Android and iOS
release apps (with a throwaway key and the example settings) to catch signing,
shrinking and manifest problems.

## Release

### Once

- **Upload key.** Create it and keep the keystore and password in two safe
  places (lost keys need Play support to reset):

  ```bash
  keytool -genkeypair -v -keystore ~/satmart-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
  ```

  Then fill in `android/key.properties` (git-ignored) with `storeFile`,
  `storePassword`, `keyAlias=upload` and `keyPassword`.
- **App id and name.** Google Play and the App Store both use the id
  `com.satmart.app` and the name `SAT MART` (`android/app/build.gradle.kts`,
  `AndroidManifest.xml`, `ios/Runner/Info.plist`, Xcode > Runner > Signing &
  Capabilities). An id cannot change after the first upload. Firebase's iOS
  app must use the same id.

- **Play Console:** turn on Play App Signing; fill in the store listing,
  content rating, data safety (phone, name, addresses, orders; payments via
  Razorpay) and a privacy policy address.
- **Apple:** select the team and enable Push Notifications in Xcode; upload
  the APNs key to Firebase, or pushes never reach iPhones.

### Each release

1. Raise `version:` in `pubspec.yaml` (`1.0.1+2` = version 1.0.1, build 2;
   the build number must always go up) and set `APP_VERSION` in
   `config/env.json` to match.
2. Tag it: `git tag v1.0.1 && git push origin v1.0.1`.
3. With the production `config/env.json` and the Firebase files in place, build:

   ```bash
   flutter build appbundle --release --obfuscate --split-debug-info=symbols/$(git describe --tags --always) --dart-define-from-file=config/env.json
   ```

   For iOS use `flutter build ipa` with the same flags.
4. Upload `build/app/outputs/bundle/release/app-release.aab` to Play's
   internal testing track, and `build/ios/ipa/*.ipa` with Transporter to
   TestFlight. Try both on a phone, then promote to production.
5. Keep that version's `symbols/` folder outside git. Without it crash
   traces cannot be read (`flutter symbolize -i crash.txt -d symbols/v1.0.1/app.android-arm64.symbols`).

To try a release build on your phone without the upload key, add
`--android-project-arg allowDebugSigning=true`. Never share that build.

CI builds both release apps on every push with a throwaway key, to catch
signing and shrinking problems early; those builds are not for Google Play or
the App Store.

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
for months. Add fields and calls; do not rename or remove them. (The move to
one shop in December 2026 removed the store addresses and `STORE_ID`. That was
only safe because no version of the app had been released yet.)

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

## Notes

- **Money.** The API speaks paise. Screens show rupees, and totals shown
  before an order is placed are a preview; the API works out the real ones.
- **Stock.** The API tells how many are left only when few are. Otherwise the
  app knows "in stock" and the API checks the quantity when the order is placed.
- **Live updates.** No realtime connection. Open order screens ask again every
  20 seconds; the shop's settings every 2 minutes; lists reload when the app
  comes back to the front. Notifications cover the rest.
- **Placing an order twice.** Each attempt carries a random key. A retry after
  a lost connection sends the same key and gets the same order back.

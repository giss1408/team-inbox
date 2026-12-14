# Team inbox

An Android app for one person: the messages every product is waiting to have sent by WhatsApp (activation, password reset, number
change), and switching an account off. Schools, events and shops are managed on each product's own web screens.

Design: `docs/superpowers/specs/2026-12-14-team-inbox-design.md`.

## What the phone account can do

It signs in with the role `support`. The server enforces the limits (`regisse-platform/auth/docs/ROLES.md`): it sends and rejects
waiting requests, finds people, and switches ordinary accounts off (with a fresh code and a reason). It cannot switch accounts back on,
grant roles or touch staff accounts.

## Before the first use

1. Deploy the `support` role of the sign-in service (`regisse-platform`, `scripts/deploy.sh auth <commit>`, `docs/staging.md` section 7).
2. In a terminal of your own, create a second super admin and keep its authenticator key offline, then the phone account:

       python3 -I tool/create_staff.py ../test_accounts/admin.json you+backup@example.com "Backup" super_admin
       python3 -I tool/create_staff.py ../test_accounts/admin.json you+inbox@example.com "Phone inbox" support

   `admin.json` is `{"phone": "...", "password": "...", "totp_secret": "..."}` of your super admin. Delete it afterwards.
3. Put the `support` authenticator on another device than the phone if you can.

## Release key

Make it once, type the passwords yourself, and keep a copy off this computer. Without it the app cannot be updated.

    keytool -genkeypair -v -keystore ~/teaminbox-release.jks -keyalg RSA -keysize 4096 -validity 10000 -alias teaminbox

Then `android/key.properties` (ignored by git):

    storeFile=/Users/<you>/teaminbox-release.jks
    storePassword=...
    keyAlias=teaminbox
    keyPassword=...

## Build and install

    export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
    flutter build apk --release --dart-define-from-file=env/staging.json
    adb install build/app/outputs/flutter-apk/app-release.apk

Use `env/prod.json` for production. The banner at the top of every screen says which one you are on. The phone needs Android 10 or
newer, a fingerprint enrolled, and WhatsApp.

## If the phone is lost

On your computer, signed in as `super_admin`, switch the `support` account off (`POST /v1/admin/users/{id}/disable`). Its session and
every later request are refused at once.

## Tests

    flutter test && flutter analyze
    (cd tool && python3 -m unittest)

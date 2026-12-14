# Team Inbox Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A small Android app in which one person sends waiting activation and reset messages for every product, limited by a new server role `support`.

**Architecture:** The sign-in service (`regisse-platform/auth`) gains the role `support` and enforces its limits. The Flutter app talks only to that service and opens WhatsApp with the link the server returns; product work stays on the web screens, reached by links.

**Tech Stack:** FastAPI, SQLAlchemy, pytest (existing). Flutter 3.50.1, Dart, `flutter_riverpod`, `dio`, `flutter_secure_storage`, `local_auth`, `url_launcher`, `mocktail`. JDK 17.

**Spec:** `team-inbox/docs/superpowers/specs/2026-12-14-team-inbox-design.md`

All paths below start at `/Users/regis/Development/com_regisse/`.

## Global Constraints

- Role name is exactly `support`, on product `auth`, app `admin`. The app accepts no other role.
- The server enforces every permission; hiding a button is never the control.
- A fresh code means `auth_time` at most 300 seconds old. A disable note is at least 10 characters.
- The app stores no password; only the refresh token, in the Android Keystore.
- Lock after 1 minute in the background and at every start. Fingerprint only; without it, full sign-in.
- Screenshots and recent-apps preview blocked, Android backup off, plain HTTP refused.
- The WhatsApp link is never logged, stored or shown.
- No Sentry, Firebase, analytics or push.
- One server per build: `env/staging.json`, `env/prod.json`. A STAGING or PRODUCTION banner on every screen.
- UI language: English (one user, the owner).
- Never print, log or commit a password, token, code or authenticator key. Never read `test_accounts/admin.json` aloud.
- Commit locally only. Push, merge and deploy need the owner's explicit yes. `regisse-platform` is public on GitHub.

## Review Focus

1. **Double tap on Send:** a second send makes the first code invalid. One tap, one request (Task 6).
2. **WhatsApp fails to open:** a password reset is already applied, so the link must be retryable without being shown (Task 6).
3. **Two requests find the token expired at once:** two refreshes look like token theft and end the session. One refresh only (Task 4).
4. **Server times have no time zone:** they are UTC; read as local time, every age is wrong (Task 4).
5. **Lock screen bypass:** Android back on the lock screen must not reveal the inbox (Task 5).

---

### Task 1: The `support` role

**Files:**
- Modify: `regisse-platform/auth/app/config.py` (product `auth`)
- Modify: `regisse-platform/auth/app/services/accounts.py:31` (`PRIVILEGED_ROLES`)
- Modify: `regisse-platform/auth/app/deps.py`, `auth/app/routers/admin.py`, `auth/app/cli.py`
- Modify: `regisse-platform/auth/tests/conftest.py`
- Create: `regisse-platform/auth/tests/test_support_role.py`

**Interfaces:**
- Produces: `deps.current_full_relay_admin` (as `current_relay_admin`, but `Forbidden("admin_only")` for product `auth` role `support`).
- Produces: `conftest.admin_headers(role="admin", phone="0700000001", *, age_s: int = 0, must_change: bool = False) -> dict` (`age_s` moves `auth_time` into the past).

- [ ] **Step 1: Branch**

Run: `git -C regisse-platform switch -c support-role`

- [ ] **Step 2: Extend `admin_headers` as described above**

- [ ] **Step 3: Write the failing tests**

```python
async def test_super_admin_creates_a_support_account_that_signs_in_to_the_admin_app(client):
    # POST /v1/admin/staff {email, display_name, product:"auth", role:"support"} -> 201 with temporary password and authenticator secret
    # POST /v1/login {email, password, product:"auth", app:"admin", totp} -> 200, role == "support", must_change_password is True

async def test_an_admin_cannot_create_or_grant_support(client):
    # POST /v1/admin/staff as "admin" -> 403; POST /v1/admin/memberships {product:"auth", role:"support"} as "admin" -> 403

async def test_support_runs_the_relay_for_every_product(client):
    # one pending registration on "flariane", one on "eventafrik"; support sees both in GET /v1/admin/relay-queue?status=pending,
    # POST .../relay/{id}/send -> 200 with url starting "https://wa.me/", POST .../reject on the other -> 204
    # GET /v1/admin/users/search?phone=... -> 200

@pytest.mark.parametrize("method,path,body", [
    ("POST", "/v1/admin/users/{id}/enable", {"note": "called and checked"}),
    ("POST", "/v1/admin/users/{id}/revoke-sessions", None),
    ("POST", "/v1/admin/memberships", {"user_id": "{id}", "product": "scolaris", "role": "director"}),
    ("DELETE", "/v1/admin/memberships", {"user_id": "{id}", "product": "flariane", "role": "customer"}),
    ("POST", "/v1/admin/staff", {"email": "x@example.com", "display_name": "X Y", "product": "auth", "role": "admin"}),
    ("POST", "/v1/admin/staff/{id}/reset", {}),
    ("GET", "/v1/admin/frozen-users", None),
    ("GET", "/v1/admin/phone-changes", None),
    ("POST", "/v1/admin/phone-changes/1/activate-now", {"note": "called and checked"}),
    ("POST", "/v1/admin/phone-changes/1/not-me", None),
])
async def test_support_is_refused(client, method, path, body):  # {id} = an existing active customer; status == 403

async def test_admin_cannot_act_on_a_support_account(client):
    # disable and revoke-sessions by "admin" on a support user -> 403 "super_admin_only"; by "super_admin" disable -> 204

async def test_support_password_is_never_reset_through_the_relay(client):
    # POST /v1/password/reset-request for the support user's phone -> 202 and the queue stays empty
```

- [ ] **Step 4: Run, expect failure**

Run: `cd regisse-platform/auth && make test ARGS=tests/test_support_role.py`
Expected: FAIL (`not_a_staff_role` / 403 on the relay).

- [ ] **Step 5: Implement**

In `config.py`, product `auth`: `apps.admin` = `["super_admin", "admin", "support"]`, `totp_roles` the same list, and add `"admin_roles"` with the same list. Add `support` to `PRIVILEGED_ROLES` and to `STAFF_ROLES`. `current_admin` stays `("super_admin", "admin")`. Use `current_full_relay_admin` on enable, activate-now, not-me, frozen-users and phone-changes. Add `"support"` to the `--role` choices in `app/cli.py`.

- [ ] **Step 6: Run the whole suite**

Run: `cd regisse-platform/auth && make test`
Expected: PASS, no failures.

- [ ] **Step 7: Commit** `feat(auth): support role for the phone inbox`

---

### Task 2: Extra limits on `support`

**Files:**
- Modify: `regisse-platform/auth/app/routers/admin.py`, `auth/app/deps.py`
- Modify: `regisse-platform/auth/tests/test_support_role.py`
- Create: `regisse-platform/auth/docs/ROLES.md` (the spec's permission table)

**Interfaces:**
- Consumes: Task 1.
- Produces error codes the app relies on: `step_up_required` (403), `note_required` (400), `password_change_required` (403), `super_admin_only` (403).

- [ ] **Step 1: Write the failing tests**

```python
async def test_disable_by_support_needs_a_fresh_code_and_a_note(client):
    # age_s=600 -> 403 step_up_required; fresh without note -> 400 note_required; note "short" -> 400;
    # fresh + 10-char note -> 204, user disabled, note in the audit row

async def test_support_cannot_disable_any_privileged_account(client):
    # targets with roles platform_admin (scolaris) and admin (fidelia), no auth membership -> 403 super_admin_only

async def test_activating_an_account_without_password_needs_a_fresh_code(client):
    # pending user with password_hash None and an activation request: support age_s=600 -> 403 step_up_required; fresh -> 200
    # a self-registered pending user (has a password): age_s=600 -> 200

async def test_support_with_a_temporary_password_cannot_use_admin_routes(client):
    # must_change=True: GET /v1/admin/relay-queue -> 403 password_change_required

async def test_admin_behaviour_is_unchanged(client):
    # admin with age_s=600 disables a customer without a note -> 204
```

- [ ] **Step 2: Run, expect failure** (`make test ARGS=tests/test_support_role.py`)
- [ ] **Step 3: Implement**, all conditions keyed on `p.product == "auth" and p.role == "support"`. `password_change_required` is raised in `current_relay_admin`. The password-less check is in the `relay_send` route, before `accounts.relay_send`.
- [ ] **Step 4: Run `make test`**, expect PASS.
- [ ] **Step 5: Commit** `feat(auth): fresh code and note for support`

---

### Task 3: App skeleton, hardened

**Files:**
- Create: `team-inbox/` (Flutter project, application id `com.regisse.teaminbox`, its own git repo)
- Create: `team-inbox/lib/core/config.dart`, `env/staging.json`, `env/prod.json`, `test/core/config_test.dart`, `test/android_hardening_test.dart`
- Modify: `android/app/src/main/AndroidManifest.xml`, `MainActivity.kt`, `android/app/build.gradle.kts`, `.gitignore`

**Interfaces:**
- Produces: `AppConfig.fromValues({required String authUrl, required String envName, required Map<String,String> links})` (throws `ArgumentError` unless `authUrl` is https and `envName` is `STAGING` or `PRODUCTION`), `AppConfig.fromEnvironment()`, fields `authUrl`, `envName`, `links`; `static const lockAfter = Duration(minutes: 1)`.

- [ ] **Step 1: Create the project**

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
flutter config --jdk-dir="$JAVA_HOME"
flutter create --platforms=android --org com.regisse --project-name teaminbox team-inbox
cd team-inbox && git init && flutter pub add flutter_riverpod dio flutter_secure_storage local_auth url_launcher && flutter pub add --dev mocktail
```
Keep the existing `docs/` folder. Read the installed `local_auth` and `flutter_secure_storage` APIs before using them.

- [ ] **Step 2: Write env files**

`env/staging.json`: `AUTH_URL` `https://auth-api.staging.regisse.com`, `ENV_NAME` `STAGING`, `LINK_SCOLARIS` `https://scolaris.staging.regisse.com/`, `LINK_EVENTAFRIK` `https://eventafrik.staging.regisse.com/equipe`, `LINK_SUPERMARKET` `https://supermarket-api.staging.regisse.com/platform/`.
`env/prod.json`: the same keys without `.staging`, `ENV_NAME` `PRODUCTION`. Fidelia has no web admin deployed: no link.

- [ ] **Step 3: Write the failing tests**

```dart
test('refuses http', () => expect(() => AppConfig.fromValues(authUrl: 'http://x', envName: 'STAGING', links: {}), throwsArgumentError));
test('refuses an unknown environment name',
    () => expect(() => AppConfig.fromValues(authUrl: 'https://x', envName: 'DEV', links: {}), throwsArgumentError));
test('manifest is hardened', () {
  final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  expect(m, contains('android:allowBackup="false"'));
  expect(m, contains('android:usesCleartextTraffic="false"'));
  expect(m, contains('android.permission.USE_BIOMETRIC'));
  expect(m, contains('android.permission.INTERNET'));
});
test('screenshots are blocked', () {
  final a = File('android/app/src/main/kotlin/com/regisse/teaminbox/MainActivity.kt').readAsStringSync();
  expect(a, allOf(contains('FLAG_SECURE'), contains('FlutterFragmentActivity')));
});
```

- [ ] **Step 4: Run `flutter test`, expect failure**
- [ ] **Step 5: Implement.** `MainActivity` as in `flariane/admin_app` (FlutterFragmentActivity + FLAG_SECURE). The manifest needs a `<queries>` entry for `https` VIEW intents so links open. `.gitignore`: `*.jks`, `key.properties`, `admin.json`.
- [ ] **Step 6: Run `flutter test` and `flutter build apk --debug --dart-define-from-file=env/staging.json`**, expect both to succeed.
- [ ] **Step 7: Commit** `feat: hardened app skeleton`

---

### Task 4: Talking to the sign-in service

**Files:**
- Create: `team-inbox/lib/data/{models.dart, auth_api.dart, token_store.dart}`
- Test: `team-inbox/test/data/auth_api_test.dart` (fake `HttpClientAdapter`)

**Interfaces:**
- Consumes: `AppConfig`.
- Produces:
  - `abstract class TokenStore { Future<String?> read(); Future<void> write(String? refreshToken); }`, `KeystoreTokenStore`, `MemoryTokenStore`
  - `class ApiError implements Exception { final int status; final String code; }` (`code` = response `detail`; `status 0`, `code 'offline'` for network errors)
  - `class Session { final String role; final bool mustChangePassword; }`
  - `class QueueItem { int id; String purpose, product, status; String? displayName, phoneMasked; DateTime createdAt /* UTC */; }`
  - `class Person { String id, status; String? displayName, phoneMasked; List<(String product, String role)> memberships; }`
  - `AuthApi(Dio dio, TokenStore store, {required void Function() onSessionEnded})` with: `Future<Session> login(String email, String password, String totp)`, `Future<Session> resume()`, `Future<void> changePassword(String current, String next)`, `Future<void> stepUp(String password, String totp)`, `Future<void> logout()`, `Future<List<QueueItem>> queue()`, `Future<Uri> send(int id)`, `Future<void> reject(int id)`, `Future<Person> findByPhone(String phone)`, `Future<void> disable(String userId, String note)`

Endpoints: `POST /v1/login {email,password,product:"auth",app:"admin",totp}` -> `{access_token, refresh_token, role, must_change_password}`; `POST /v1/refresh {refresh_token}`; `POST /v1/logout {refresh_token}`; `POST /v1/password/change {current_password,new_password}`; `POST /v1/step-up {password,totp}` -> `{access_token}`; `GET /v1/admin/relay-queue?status=pending`; `POST /v1/admin/relay/{id}/send` -> `{url}`; `POST /v1/admin/relay/{id}/reject`; `GET /v1/admin/users/search?phone=`; `POST /v1/admin/users/{id}/disable {note}`.

- [ ] **Step 1: Write the failing tests**

```dart
test('login stores only the refresh token');                 // store holds refresh token; password appears nowhere in it
test('a role other than support is refused and logged out'); // role "super_admin" -> ApiError code 'not_support', /v1/logout called, store empty
test('two calls hitting 401 refresh once');                  // queue() twice in parallel: exactly one /v1/refresh, both succeed
test('a refused refresh ends the session');                  // 401 session_expired: store empty, onSessionEnded called once
test('server times without a zone are UTC');                 // "2026-12-14T10:00:00" -> createdAt == DateTime.utc(2026, 12, 14, 10)
test('after a password change the session is renewed');      // /v1/password/change then /v1/refresh; mustChangePassword false
test('a network failure is ApiError offline');
test('send returns only wa.me https links');                 // url "https://evil.example/x" -> ApiError code 'bad_link'
```

- [ ] **Step 2: Run `flutter test test/data`, expect failure**
- [ ] **Step 3: Implement.** Access token in memory only. One shared refresh `Future`; a request is retried once after it. No logging interceptor.
- [ ] **Step 4: Run `flutter test`**, expect PASS.
- [ ] **Step 5: Commit** `feat: sign-in service client`

---

### Task 5: Sign-in and lock

**Files:**
- Create: `team-inbox/lib/core/{session_controller.dart, biometrics.dart}`, `lib/features/auth/{sign_in_screen.dart, new_password_screen.dart, lock_screen.dart}`, `lib/app.dart`
- Modify: `lib/main.dart`
- Test: `team-inbox/test/features/session_test.dart`

**Interfaces:**
- Consumes: `AuthApi`, `TokenStore`, `AppConfig`.
- Produces: `abstract class Biometrics { Future<bool> available(); Future<bool> confirm(String reason); }` (biometric only, no PIN fallback); `enum SessionState { signedOut, mustChangePassword, locked, open }`; `sessionProvider` (`Notifier<SessionState>`) with `signIn(email, password, totp)`, `unlock()`, `lock()`, `signOut()`, `onPaused(DateTime)`, `onResumed(DateTime)`; `EnvBanner` widget wrapping every screen.

- [ ] **Step 1: Write the failing tests**

```dart
test('a stored token starts locked, never open');
test('unlock with a matching fingerprint opens');
test('a failed or cancelled fingerprint stays locked');
test('no fingerprint enrolled: no token is kept, full sign-in every start');
test('59 seconds in the background stays open, 60 seconds locks');
test('a temporary password goes to the new-password screen, then opens');
testWidgets('Android back on the lock screen does not show the inbox');   // handlePopRoute, inbox finder stays empty
testWidgets('the environment banner is on the sign-in, lock and inbox screens');
testWidgets('totp_not_set_up, invalid_credentials, invalid_totp, login_locked each show their own sentence');
// invalid_totp: "Wrong or already used code. Wait for the next one."  login_locked: "Too many attempts. Try again in 15 minutes."
```

- [ ] **Step 2: Run, expect failure**
- [ ] **Step 3: Implement.** The lock screen replaces the whole navigator (not a pushed route or dialog). Passwords and codes are cleared from their fields after each attempt; those fields disable autocorrect and suggestions.
- [ ] **Step 4: Run `flutter test`**, expect PASS.
- [ ] **Step 5: Commit** `feat: sign-in and fingerprint lock`

---

### Task 6: The inbox

**Files:**
- Create: `team-inbox/lib/features/inbox/{inbox_controller.dart, inbox_screen.dart}`, `lib/features/step_up_dialog.dart`
- Test: `team-inbox/test/features/inbox_test.dart`

**Interfaces:**
- Consumes: `AuthApi`, `sessionProvider`.
- Produces: `Future<T?> withStepUp<T>(BuildContext context, AuthApi api, Future<T> Function() action)` (runs `action`; on `step_up_required` asks password and code, calls `stepUp`, runs `action` once more; null if cancelled); `linkOpenerProvider` (`Future<bool> Function(Uri)`).

Purpose labels: `activation` "Activation", `password_reset` "Password reset", `phone_change` "New number code", `phone_change_alert` "Warn old number", `phone_changed_notice` "Number changed notice".

- [ ] **Step 1: Write the failing widget tests**

```dart
testWidgets('rows show product, kind, name, masked number and age, oldest first');
testWidgets('two quick taps on Send make one request');
testWidgets('send opens the link and the link text is nowhere on screen');
testWidgets('if WhatsApp does not open, "Open again" reopens the same link without a new send');
testWidgets('step_up_required asks password and code, then sends once');
testWidgets('reject asks to confirm; cancel does nothing');
testWidgets('request_closed or request_not_found: "Already handled" and the list reloads');
testWidgets('relay_not_allowed_for_privileged: "Staff account: handle it from the computer"');
testWidgets('offline: message shown and no old rows kept');
testWidgets('200 rows: "Showing the 200 oldest"');
testWidgets('no overflow at 320 px wide with text scale 2.0');
testWidgets('pull to refresh and coming back to the app both reload');
```

- [ ] **Step 2: Run, expect failure**
- [ ] **Step 3: Implement.** The pending link lives in the controller's memory only and is dropped on lock, sign-out or "Done".
- [ ] **Step 4: Run `flutter test`**, expect PASS.
- [ ] **Step 5: Commit** `feat: inbox with send and reject`

---

### Task 7: Find a person, products, settings

**Files:**
- Create: `team-inbox/lib/features/{people/find_screen.dart, products_screen.dart, settings_screen.dart, home_shell.dart}`
- Test: `team-inbox/test/features/people_test.dart`

**Interfaces:**
- Consumes: `AuthApi.findByPhone`, `AuthApi.disable`, `withStepUp`, `linkOpenerProvider`, `AppConfig.links`, `sessionProvider`.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('search shows name, state, masked number, products and roles');
testWidgets('user_not_found and invalid_phone show their own sentence');
testWidgets('Switch off needs a reason of 10 characters before the button is enabled');
testWidgets('Switch off asks for the code, then shows "disabled"');
testWidgets('a staff account: super_admin_only shows "Staff account: handle it from the computer"');
testWidgets('there is no button to switch an account back on');
testWidgets('products lists one button per configured link and opens it');
testWidgets('sign out clears the token and returns to sign-in');
```

- [ ] **Step 2: Run, expect failure**
- [ ] **Step 3: Implement.** Three tabs (Inbox, Find a person, Products); settings behind an icon showing server address, environment, sign out.
- [ ] **Step 4: Run `flutter test` and `flutter analyze`**, expect PASS and "No issues found".
- [ ] **Step 5: Commit** `feat: find a person, product links, settings`

---

### Task 8: Accounts, release build, live test

**Files:**
- Create: `team-inbox/tool/create_staff.py`, `tool/test_create_staff.py`, `README.md`
- Modify: `team-inbox/android/app/build.gradle.kts` (release signing from `key.properties`)

**Interfaces:**
- Consumes: `POST /v1/admin/staff`, `test_accounts/admin.json` `{"phone","password","totp_secret"}`.
- Produces: `python3 -I tool/create_staff.py <admin.json> <email> <name> <support|super_admin>`; `totp(secret: str, at: float) -> str`.

- [ ] **Step 1: Write the failing test**

```python
def test_totp_matches_rfc_6238():
    assert totp("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", 59) == "287082"
```

- [ ] **Step 2: Run `python3 -m unittest` in `tool/`, expect failure**
- [ ] **Step 3: Implement the script** (standard library only; model on `test_accounts/activate.py`). It refuses any URL but `.staging.` unless `--production` is given, refuses to run when stdout is not a terminal, and prints the temporary password and authenticator key once. **The owner runs it, never the agent.**
- [ ] **Step 4: Run the test**, expect PASS.
- [ ] **Step 5: Release signing.** `build.gradle.kts` reads `android/key.properties` (ignored by git); a release build without it fails with a message, never falls back to debug keys. README: the owner makes the key with `keytool -genkeypair -v -keystore ~/teaminbox-release.jks -keyalg RSA -keysize 4096 -validity 10000 -alias teaminbox` and keeps a copy off this Mac.
- [ ] **Step 6: README:** install, both accounts, the lost-phone steps (switch the `support` account off as `super_admin`), the permission table.
- [ ] **Step 7: Commit** `feat: staff script, release signing, readme`
- [ ] **Step 8 (owner yes needed): deploy.** Merge `support-role` into `main` and push; wait for green CI; on the server run `scripts/deploy.sh auth <commit>` (`regisse-platform/docs/staging.md` section 7). This Mac has no SSH key: the owner runs it.
- [ ] **Step 9 (owner): accounts.** Create the second `super_admin` (authenticator key kept offline) and the `support` account with the script; delete `admin.json`.
- [ ] **Step 10 (owner + agent): install.** Phone with USB debugging; `flutter build apk --release --dart-define-from-file=env/staging.json`; `adb install build/app/outputs/flutter-apk/app-release.apk`.
- [ ] **Step 11: live test on staging** with `test_accounts/accounts.json`: activate the four from the phone and sign each in; switch one off and check its sign-in is refused; check a screenshot is blocked; lost-phone drill (switch `support` off from the computer: the app returns to sign-in on its next action). Record results in `README.md`.

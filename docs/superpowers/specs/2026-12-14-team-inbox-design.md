# Team inbox: design (2026-12-14)

Status: approved 2026-12-14. Refined while planning (marked *added in planning*).

## Intent
One person runs several products on the shared platform. Activations and password resets wait for that person, spread over different
screens. The team inbox is a small Android app that puts them in one list, so they can be sent from the phone by WhatsApp.

## Goals
- One list of waiting requests for every product: activation, password reset, number-change messages.
- Send by WhatsApp in two taps, or reject.
- Find a person by phone number and switch the account off if something is wrong.
- A lost or stolen phone does limited damage and is shut out from the computer at once.

## Not goals
- No school, event, merchant or supermarket management. The app links to each product's own web screens.
- No creating staff, granting roles, re-enabling accounts or confirming a number change early.
- No iPhone build, no store listing, no push notifications, no offline use.
- Flariane keeps its own admin app.

## Approaches
| Approach | Trade-off | Result |
|---|---|---|
| Shortcuts to the existing web screens | Almost free; no single list | Rejected |
| Small inbox app over the sign-in service | Small; limited damage if stolen; product work stays on the web | **Chosen** |
| Full console for all products | Much new server work, two interfaces to maintain, one phone holds everything | Rejected |

## Accounts and permissions

### New role: `support` on the `auth` product
The existing `admin` role can grant any role that is not privileged (director, merchant, cashier...), so it is too wide for a phone.

`support` signs in with email, password and authenticator code. It is a privileged role: only a `super_admin` creates, resets or
disables it, and its password is never reset through the WhatsApp queue.

| Action | `support` |
|---|---|
| Read the queue (all products), send | yes |
| Reject, or send again a request already sent | yes, with a fresh code (*added after review*) |
| Send a password reset | yes, with a fresh code (existing rule) |
| Send an activation to an account that has no password yet (staff enrolled by a product) | yes, with a fresh code (new rule) |
| Find a person by phone or email | yes |
| Switch an ordinary account off | yes, with a fresh code and a written reason (new rule) |
| Re-enable, activate a number change now, end sessions only | no |
| Grant or remove roles, create or reset staff | no |
| Switch off a staff account (any privileged role) | no |

The server enforces every line. The app hiding a button is not the control.

### Change to the sign-in service (`regisse-platform/auth`)
- Add `support` to the `auth` product: its admin app, its authenticator roles and its relay roles; add it to the privileged roles and to
  the staff roles that only a `super_admin` may act on.
- Require a fresh code and a note of 10+ characters when `support` disables an account; refuse it on any privileged account.
- Require a fresh code when `support` sends an activation to an account without a password.
- *Added after review:* require a fresh code when `support` rejects a request or sends a code a second time.
- Refuse `support` on enable, activate-now, not-me, session revocation and memberships.
- *Added in planning:* refuse `support` on the frozen-users and number-change lists, and on every admin route while it still has a
  temporary password (today the server does not check this).
- No database migration expected (roles are rows of text).
- Tests: one per line of the table, including refusals; the existing auth tests stay green.
- On a branch; staging deploy only with the owner's approval.

### Two super admins
Before the phone account is used, a second `super_admin` is created and its authenticator key kept offline. It is the way back in if
the first one is lost.

## The app

Flutter, Android only, installed by file on the owner's phone. New folder `team-inbox`, its own repository, no remote until the owner
asks.

### Screens
1. **Sign in:** email, password, authenticator code. Done once; then the fingerprint unlocks.
2. **Inbox:** the list, oldest first. Each row: product, kind, name, masked number, age. Pull to refresh; it also refreshes when the
   app comes back. Buttons: **Send on WhatsApp**, **Reject** (with a confirmation).
3. **Find a person:** phone number; shows name, state, products and roles; **Switch off** (reason, then code).
4. **Products:** buttons that open each product's web screens in the browser.
5. **Settings:** which server, sign out.

A banner shows **STAGING** or **PRODUCTION** on every screen.

*Added in planning:* a first sign-in with a temporary password asks for a new one. The `support` account and the second super admin
are created with a small script the owner runs, since no web screen does it. The app refuses any role other than `support`.

```
[STAGING]  Team inbox                         (3)
  Scolaris    activation   Awa K.   ••10   2 h
              [Send on WhatsApp]  [Reject]
  eventAfrik  password     Jean B.  ••11   5 min
              [Send on WhatsApp]  [Reject]
  Inbox        Find a person        Products
```

### Security
- Session token in the Android Keystore. No password is ever stored.
- Locks after 1 minute in the background and at every start. Fingerprint only; without it, a full sign-in.
  *Known limit:* Android may also accept a face unlock it rates as biometric; the app cannot exclude it.
- Screenshots and the recent-apps preview are blocked. Android backup is off. Plain HTTP is refused.
- The WhatsApp link holds the code: it is handed to WhatsApp and never logged, stored or shown by the app.
  *Added after review:* it stays in memory across a lock, hidden until unlocked, because a password reset cannot be sent twice;
  signing out drops it.
- No crash reporting or analytics service.
- One server per build (`env/staging.json`, `env/prod.json`), so staging and production cannot be mixed up.
- Signed with the owner's own release key, kept out of the repository.
- Recommended: keep the authenticator for this account on another device than the phone.

### Errors
- No network: the list says so and shows no old data.
- A code is accepted once: a second code prompt right after sign-in asks to wait for the next one.
- 5 wrong attempts lock sign-in for 15 minutes; the app says so.
- A request already handled elsewhere disappears on refresh, with a short message.
- Session ended from the computer: back to sign in, stored token erased.

### If the phone is lost
On the computer, a `super_admin` switches the `support` account off. This ends its sessions and every later request at once.

## Remaining risks
- Someone who holds the unlocked phone, past the fingerprint, can send waiting activation codes to numbers already in the queue.
- If the authenticator is on the same phone, the fresh code adds little against a thief who unlocks both.
- The sign-in session lasts 30 days, renewed by use.
- Without push, a request waits until the app is opened.

## Testing
- Server: tests for the permission table.
- App: unit and widget tests against a fake server (lock, expired session, each error above, small screen and large text).
- Live on staging, with the four test accounts: activate each from the phone, sign in with it, switch one off, then a lost-phone drill.

## Tooling
Flutter 3.50.1, the Android SDK and JDK 17 are installed on this Mac.

## Left to the builder
Package choices (start from those of `flariane/admin_app`, without Sentry and Firebase), visual style, file layout.

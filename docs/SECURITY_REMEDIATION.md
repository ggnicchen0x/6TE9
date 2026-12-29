# Compass Security Remediation

What changed in this pass, why, what it requires from the operator, and how each change was verified. The findings are numbered as in [SECURITY_AUDIT.md](SECURITY_AUDIT.md).

## Files changed

Client repository (`3106-main/`, tracked by git):

| File | Change | Findings |
|---|---|---|
| `ThreeOneOSSix/helpers/ByteAuthService.swift` | Adds `enum CompassEndpoint` (HTTPS origin). Ephemeral `URLSession`. `validate(token:licenseKey:)` overload. `handleActivationURL` validates with the server before persisting. Adds `isPlausibleUDID`. | H-02, H-03, I-03 |
| `ThreeOneOSSix/helpers/CloudPatchService.swift` | Uses `CompassEndpoint.baseURLString`. | H-02 |
| `ThreeOneOSSix/helpers/AppUpdateChecker.swift` | Status URL built from `CompassEndpoint.baseURLString`. | H-02 |
| `ThreeOneOSSix/Info.plist` | Removes the `NSExceptionDomains` cleartext exception for the API host. `NSAllowsLocalNetworking` is kept. Adds a comment. Plist parses after the edit. | H-02 |
| `Tests/run_transport_policy_tests.sh` (new) | Static checks: HTTPS origin, no cleartext origin, no ATS insecure-loads exception, no `NSAllowsArbitraryLoads`, ephemeral session on auth paths, no `URLSession.shared` in auth or patch code, deep-link persistence after validation. | H-02, H-03 |
| `Tests/run_policy_tests.sh` | Calls the transport policy test. | H-02, H-03 |
| `.github/workflows/build-unsigned-ipa.yml` | `permissions: contents: read` (was `write`). `persist-credentials: false` on checkout. | M-09 |
| `docs/SECURITY_AUDIT.md`, `docs/SECURITY_REMEDIATION.md`, `docs/RELEASE_SECURITY_CHECKLIST.md`, `docs/REMAINING_SECURITY_RISKS.md` (new) | Reports. | n/a |

Backend (`../backend/`, outside the git repository, so these are not in git history):

| File | Change | Findings |
|---|---|---|
| `config.py` | Secret and admin-credential defaults removed. Random per-process values outside production (`model_post_init`). Production validation rewritten (`validate_production_secrets`). Legacy admin key off by default. `TELEGRAM_WEBHOOK_SECRET` and `ALLOW_AUTO_DB_RECOVERY` added, both off or empty by default. | C-01, H-04, C-02, C-03 |
| `main.py` | Production validation is no longer caught at import. `preflight_database_health` no longer deletes on lock errors and no longer recovers unless opted in. Removed the per-boot `DELETE` of release tables. Split reseller migrations so each runs independently. Wipe endpoint rejects empty keys and needs the legacy flag. | C-01, C-03, H-01, H-05, M-06 |
| `routes/telegram.py` | `_webhook_secret_ok()` checks the Telegram secret header on both webhooks. Authorized-ID check denies when the list is empty. Webhook registration passes `secret_token` and refuses without the server secret. | C-02 |
| `routes/seller_routes.py` | Seller webhook registration passes `secret_token` and refuses without the server secret. | C-02 |
| `tests/test_reseller_suite.py` | Pins the test database to a scratch file and runs both schema paths. Environment is `development`. | H-06, M-06 |
| `tests/test_security_regressions.py` (new) | 18 regression tests for the findings above. | all of the above |
| `.gitignore` | Ignores `auth_gateway.sql` and test databases. | M-05 |

Not changed on purpose: anything under `ThreeOneOSSix/exploit/`, `kexploit/`, `helpers/AntiDetection.m`, or `backend/storage/patches/`. See the scope note in the audit.

## Required operator actions before deploying

Work through these in order. Nothing here was done on a live system.

1. **Rotate every secret that was in the old defaults.** Treat the values in `config.py` history as exposed: `SECRET_KEY`, `HMAC_SECRET`, `ADMIN_API_KEY`, and the admin username and password hashes. Effects of rotation:
   - `SECRET_KEY` rotation signs out every admin and seller session.
   - `HMAC_SECRET` rotation breaks every shipped client build, because the same key is embedded in the app (H-09). Ship a client that does not depend on it first, or accept that installed builds stop validating until updated.
   - `ADMIN_API_KEY` rotation breaks any script that uses it.
   This pass did not rotate anything. Schedule it.
2. **Set the Telegram webhook secret.** Add `TELEGRAM_WEBHOOK_SECRET` to the environment. Use 32 or more characters. Telegram accepts letters, digits, underscore and hyphen, up to 256 characters. Then re-register each admin and seller bot from its panel. Until re-registration, Telegram keeps sending updates without the header, and those updates now get a 403. This is the intended result, but the bots will look dead until the re-registration is done.
3. **Keep `ALLOW_LEGACY_ADMIN_API_KEY=false`** (already the default). If any script used `x-admin-key`, move it to a Bearer token from a JSON `POST /admin/login` or to the admin session cookie. Do not re-enable the flag in production; production validation refuses it.
4. **Serve TLS on the API origin** (`https://fi7.bot-hosting.cloud:25037`) before shipping the client build. The client now refuses to reach the server over HTTP. Then set `COOKIE_SECURE=true` for the admin panel and remove the `http://` entry from `ALLOWED_ORIGINS`.
5. **Confirm the production secrets are present** before the next start. The server now stops if `SECRET_KEY`, `HMAC_SECRET` or `ADMIN_API_KEY` is shorter than 32 characters, if `ADMIN_USER` is empty, or if no admin password hash is set. The current `.env` passes these checks on this machine, but verify the same on the host.
6. **Leave `ALLOW_AUTO_DB_RECOVERY` unset.** Recovery is now a manual step. Back up `auth_gateway.db` before any restart after an incident, and restore by hand if needed.
7. Do not run `/api/v1/admin/wipe-all` on the live host. It is disabled by default now, and enabling it deletes every table.

## Behaviour changes to expect

- Telegram: updates without the webhook secret get a 403. Users not on an authorized list get the existing "not authorized" reply. An empty authorized list now means nobody is authorized, where it used to mean everybody.
- Admin API: `x-admin-key` no longer works unless `ALLOW_LEGACY_ADMIN_API_KEY=true` (non-production only).
- Startup: a missing or weak production secret stops the process with a `PRODUCTION SECURITY FAILURE` message naming the variable. It does not start with a warning.
- Database: a corrupt-looking file is left in place and a critical log line is written. A locked file is treated as busy, not corrupt.
- Client: with the new build and no TLS on the server, login and heartbeat fail with network errors.
- Client: the deep link `compass://activate` only logs the user in after the server accepts the token. A link from a stale or forged token does nothing.

## Verification

Backend (scratch virtualenv, Python 3.13, pytest, against a scratch SQLite file):

| Suite | Result |
|---|---|
| `tests/test_security_regressions.py` (18 tests) | 18 passed |
| `tests/test_reseller_suite.py` (14 tests, existing) | 14 passed, after the fixture and migration fixes below |
| `pytest tests` (combined) | 32 passed |

Fixes made while getting the existing suite green, which are real defects and not test-only changes:
- The per-boot release-table `DELETE` was removed (H-01).
- The reseller `ALTER` statements were skipped whenever the `safe_status` `ALTER` failed, which happens on every fresh database. They now run independently (M-06).
- The suite used `database.models.init_db()` alone, which does not create the columns the app reads. It now runs both schema paths (M-06).

Client and CI:

| Check | Result |
|---|---|
| `bash Tests/run_transport_policy_tests.sh` on the current tree | OK |
| Same script against a copy with the cleartext origin restored | FAIL (expected) |
| `plistlib` parse of `Info.plist` | OK |
| `git diff --stat` in the client repo | 6 modified files, 2 untracked (see table) |
| Swift compile of changed files | **Not run.** There is no Xcode toolchain on this Windows host. Review the diff of `ByteAuthService.swift` and build on the macOS runner before release. |
| Workflow file | Edited and reviewed. Not executed. |

## Rollback

- Client: revert `CompassEndpoint.baseURLString` to the previous origin and restore the ATS exception to reintroduce cleartext. Not recommended.
- Backend: each change is isolated. The fail-closed startup check is the one most likely to need a temporary bypass during a rushed rollout. Set the missing variables rather than removing the check.

# Compass Security Audit

Scope: the iOS client (`ThreeOneOSSix/`), the Python backend (`../backend/`), the Info.plist and entitlements, and the GitHub Actions workflow in this repository.

This document lists what was reviewed, what was found, and what state each finding is in after the remediation pass. Secret values are not reproduced anywhere in this report. Locations are given by file and line.

Companion documents: [SECURITY_REMEDIATION.md](SECURITY_REMEDIATION.md), [RELEASE_SECURITY_CHECKLIST.md](RELEASE_SECURITY_CHECKLIST.md), [REMAINING_SECURITY_RISKS.md](REMAINING_SECURITY_RISKS.md).

## Method and limits

- Static review of the code paths for authentication, session handling, secret storage, transport, deep links, database lifecycle, admin and seller routes, Telegram webhooks, enrollment, update checks, archive extraction and CI.
- Backend tests were run in a scratch virtualenv against a scratch SQLite database. Live data was not touched.
- Swift was **not compiled**. The host is Windows and there is no Xcode toolchain. The Swift changes were checked by reading them and by the static transport policy test. The macOS GitHub Actions workflow is the place to compile.
- Not reviewed in depth: most of the HTML rendering in `main.py` and `routes/*`, `credit_service.py`, `release_service.py`, `realtime.py`, the bulk of the Swift views, the localization bundles, and the packaged IPA.
- **Explicitly out of scope:** the exploit and sandbox-escape components (`ThreeOneOSSix/exploit/`, `ThreeOneOSSix/kexploit/`, `ThreeOneOSSix/helpers/AntiDetection.m`, `Hotd0gShim`, `sandbox_escape`) and the game-patch payloads in `backend/storage/patches/`. They were not assessed for remediation and were not changed. Hardening or extending that functionality is outside what this pass does.
- The earlier `AUDIT_REPORT.md` (dated 2026-11-27, in the parent folder) says HTTPS was enforced for CloudPatchService and that the HMAC key was obfuscated. Both statements are true only in a narrow sense. At the start of this pass the client still used `http://` for every API call, and the obfuscation is a single-byte XOR. This report supersedes that one.

## Summary

| Severity | Found | Fixed | Partial | Open |
|---|---|---|---|---|
| CRITICAL | 3 | 3 | 0 | 0 |
| HIGH | 9 | 6 | 0 | 3 |
| MEDIUM | 9 | 0 | 3 | 6 |
| LOW | 2 | 0 | 0 | 2 |
| INFORMATIONAL (verified OK) | 4 | n/a | n/a | n/a |

Total weaknesses found: 23 (plus 4 informational items that were checked and found sound).

## Findings

Status key: **Fixed** = remediated and covered by a test or static check. **Partial** = mitigated, with a known gap. **Open** = not changed; see REMAINING_SECURITY_RISKS.md.

### CRITICAL

**C-01. Hardcoded fallback secrets and default admin credentials in source.** Fixed.
- Where: `backend/config.py` (pre-fix lines 30-38). Fallback values for the JWT signing key, the HMAC key, the legacy admin API key, the admin username, and the SHA-256 hashes of the admin username and password were committed as defaults. A comment next to them stated the login in clear text.
- Impact: any deployment that started without the environment variables ran with public keys. Anyone who had read the source could mint admin JWTs (the admin session is a JWT signed with the same key) or use the legacy `x-admin-key` header.
- Protection before: `validate_production_secrets()` checked two of the three keys against two literal defaults, did not check the HMAC key or the admin hashes, and was wrapped in a `try` that only logged a warning (`main.py`, pre-fix lines 106-110). The server started anyway.
- Remediation: defaults removed. Outside production, missing secrets become random per-process values (`config.py:87-98`). In production, `validate_production_secrets()` (`config.py:100-119`) requires each secret to be at least 32 characters, requires `ADMIN_USER` and an admin password hash, and refuses `ALLOW_LEGACY_ADMIN_API_KEY=true`. `main.py:108` no longer catches the error, so startup stops.
- Verification: `tests/test_security_regressions.py` (production rejects empty, short, or missing values; development generates distinct random values; source contains no secret literals). The live `.env` was checked against the new rules and passes. Only variable names were printed.
- **Action required by the owner:** every value that was in the old defaults must be treated as exposed (it is in git history and in any copy of this source). Rotate them. This was not done here because it touches live credentials.

**C-02. Telegram webhooks accept unauthenticated updates, and the authorized list defaults to allow-all.** Fixed.
- Where: `backend/routes/telegram.py` `telegram_webhook` (now line 93) and `seller_telegram_webhook` (now line 159). The authorization check was `if authorized and user_id not in authorized` (now lines 113 and 188), so an empty authorized list permitted everyone.
- Impact: the webhook URLs are public. A POST with any `message.from.id` and a `/genkey`, `/addreseller`, `/resellerpass`, or `/deletekey` command was executed as the bot owner.
- Remediation: `_webhook_secret_ok()` (`routes/telegram.py:54-65`) requires the `X-Telegram-Bot-Api-Secret-Token` header to match `TELEGRAM_WEBHOOK_SECRET`, and rejects everything when the variable is empty. Registration now passes `secret_token` to `setWebhook` and refuses to register without the secret (`routes/telegram.py` admin register, `routes/seller_routes.py` seller register). Empty authorized lists now deny.
- Verification: `test_telegram_webhook_rejects_missing_secret_header`, `..._fails_closed_when_secret_unset`, `..._rejects_wrong_secret_header`, `test_seller_telegram_webhook_rejects_missing_secret_header`, and `test_authorized_ids_empty_means_deny_all`.

**C-03. The database was deleted on a lock error, then restored from a schema-only snapshot.** Fixed.
- Where: `backend/main.py` `preflight_database_health()` (line 314). Any exception from the integrity check was treated as corruption, including `database is locked` after a 5-second timeout. The code then copied the live file, deleted `auth_gateway.db`, `-wal` and `-shm`, and restored from `auth_gateway.sql`.
- Impact: a second process holding the database, or a transient lock on startup, deleted the live data. `auth_gateway.sql` contains no `INSERT` statements, so the "restore" produced an empty schema. Every license, reseller, ledger row and audit entry written since startup would be lost without a warning.
- Remediation: `sqlite3.OperationalError` (busy or locked) returns without touching files (`main.py:332-336`). Real corruption no longer deletes or replaces anything unless `ALLOW_AUTO_DB_RECOVERY=true` (`main.py:349-355`). The default is off, and the function logs a critical message instead.
- Verification: `test_corrupt_database_is_not_deleted_by_default` (bytes and file list unchanged) and `test_healthy_database_is_left_untouched`.

### HIGH

**H-01. Every startup erased the release and acknowledgment tables.** Fixed.
- Where: `main.py` `init_db()` (line 378), previously `DELETE FROM package_releases` and `DELETE FROM user_release_acknowledgments` in an unconditional block.
- Remediation: the DELETE statements are removed. The block's remaining ALTERs were also split so one duplicate-column error no longer skips the reseller upgrades (`main.py:459-482`).
- Verification: `test_startup_does_not_truncate_release_tables` (static).

**H-02. Client sent credentials and session tokens over cleartext HTTP, with an ATS exception for the host.** Fixed (requires TLS on the server, see below).
- Where: `ByteAuthService.swift:18` (now `CompassEndpoint`), `CloudPatchService.swift:51`, `AppUpdateChecker.swift:48`, and `Info.plist` (pre-fix `NSExceptionDomains` block for the host with `NSExceptionAllowsInsecureHTTPLoads`).
- Impact: the license key, the session token, the device hash and the signed request all crossed the network unencrypted. Any on-path attacker could read or replay them.
- Remediation: one constant, `CompassEndpoint.baseURLString = "https://fi7.bot-hosting.cloud:25037"` (`ByteAuthService.swift:18-20`). The cleartext ATS exception is removed. `NSAllowsLocalNetworking` stays because the Wi-Fi transfer feature needs it.
- **Deployment prerequisite:** the server must serve TLS on that origin before a build that includes this change is released. Until then, the app cannot reach the server. This is a deliberate trade-off. Reverting it means changing one line, but that reintroduces the finding.
- Verification: `Tests/run_transport_policy_tests.sh` passes on the tree, and fails on a copy with `http://` restored (checked). It is wired into `Tests/run_policy_tests.sh`, which CI runs.

**H-03. Deep link `compass://activate` wrote credentials to the Keychain without checking them.** Fixed.
- Where: `ByteAuthService.swift` `handleActivationURL` (now line 590), previously writing the token, key and `expires_at` directly. An expiry of `LIFETIME` also disabled the local expiry check (`startHeartbeat` returns early for lifetime).
- Impact: any app or web page could open `compass://activate?...` and plant a token, license key and lifetime flag. The planted state was then treated as a valid login until the heartbeat ran, and the heartbeat was skipped for `LIFETIME`.
- Remediation: the token is validated with `/api/v2/auth/validate` before anything is stored (`ByteAuthService.swift:604-623`). The server's `expires_at` is used, not the URL's. The UDID from the URL is accepted only if it has hex and dash characters only, and only after validation (`isPlausibleUDID`, line 626). Length limits apply to the key and token.
- Verification: the transport policy test asserts that persistence follows validation and is gated on `result.valid`.

**H-04. Legacy static admin key accepted by default.** Fixed.
- Where: `config.py:24` (default was `true`), `main.py` `verify_admin_session` (line 789), header branch.
- Impact: with the default key in source (C-01), the header alone granted an admin session.
- Remediation: default `false`. Production validation rejects `true` (`config.py:117-119`).
- Verification: `test_legacy_admin_header_rejected_when_flag_off`, `test_production_rejects_legacy_admin_key_flag`.
- Operational note: any script that used `x-admin-key` must switch to the Bearer token or the cookie, or set `ALLOW_LEGACY_ADMIN_API_KEY=true` for that environment only.

**H-05. Unguarded destructive endpoint with an empty-key bypass.** Fixed.
- Where: `main.py` `api_wipe_all` (line 4616), `POST /api/v1/admin/wipe-all`. It deletes all rows in nine tables.
- Impact: when the configured key was empty, an empty `x-admin-key` header matched. The endpoint was also not gated by the legacy flag.
- Remediation: an empty configured key or empty header is rejected. The endpoint now requires `ALLOW_LEGACY_ADMIN_API_KEY=true` as well, so it is disabled by default.
- Verification: `test_wipe_endpoint_rejects_empty_configured_key`, `test_wipe_endpoint_disabled_without_legacy_flag`.

**H-06. The existing test suite ran destructive operations against whatever database the environment named.** Fixed.
- Where: `backend/tests/test_reseller_suite.py`. Its fixture ran `init_db()` and deletes against the configured `DATABASE_URL`, which in the default setup is the live `auth_gateway.db`.
- Remediation: the module pins `DATABASE_URL` to a scratch file in `backend/`, pins `ENVIRONMENT=development`, and runs both schema paths. Environment variables take precedence over `.env`.
- Verification: `pytest tests` in a scratch venv gives 32 passed (14 existing, 18 new). The live database file was not opened by the test runs.

**H-07. Enrollment callback issues a session token with no caller authentication, and puts the token in URLs.** Open.
- Where: `routes/enroll.py` `enroll_callback` (line 99). Anyone who POSTs a plist-shaped body with a UDID and a known license key binds that key to the UDID and receives a JWT (lines 189-195). The token is then placed in the redirect URL (line 211) and in the `compass://activate` link (line 225).
- Impact: a license key that has been shared or resold can be bound to an arbitrary device. The token appears in browser history, server access logs and the app-launch URL.
- Why not fixed here: Apple's OTA profile callback cannot carry caller credentials, so the design needs a decision. Recommended direction is a one-time pickup code (see REMAINING_SECURITY_RISKS.md). The client-side change in H-03 means the token is at least verified before use.

**H-08. Stored and reflected HTML injection. No output escaping anywhere in the backend.** Open.
- Where: `html.escape` is not called in `main.py` or in any `routes/*.py` file (grep count 0). Interpolated values include customer and reseller names and notes, license notes, and the `msg` and `err` query parameters. Examples: `main.py:3012`, `3836`, `3957`, `4139`, `5616`; `routes/seller_routes.py:1031`, `1638`, `2473`; `routes/telegram.py:1040`; `routes/enroll.py:363`.
- Impact: a reseller or customer name containing markup renders in the admin dashboard for the admin. A crafted `?msg=` link executes script in the admin's session on the admin pages.
- Why not fixed here: roughly 20 render sites across admin, seller and Telegram pages. A partial fix would look complete and not be. The right fix is either Jinja2 autoescape for the templates or escaping at every interpolation, plus a CSP. See REMAINING_SECURITY_RISKS.md.

**H-09. Client-side "HMAC" key is shared and recoverable.** Open.
- Where: `ByteAuthService.swift:39-51` and `CloudPatchService.swift:52-64`. The key is XOR-masked with a single byte and is identical in both files. The server verifies the same key in `verify_hmac_signature` (`main.py:750`).
- Impact: any copy of the binary yields the key, so the signature authenticates nothing. It only blocks unmodified replays for 60 to 180 seconds, and the anti-replay cache is in memory.
- Why not fixed here: a real fix needs a per-device or per-session secret issued by the server, which is a protocol change. The current obfuscation is retained and documented as not a control.

### MEDIUM

**M-01. Admin and seller session revocation is in memory only.** Open.
- Where: `main.py:782` (`revoked_admin_tokens`), `routes/seller_routes.py:53` (`revoked_seller_tokens`). Login lockouts (`admin_lockouts`, `attempt_history`, `endpoint_history`) are also in memory.
- Impact: a logged-out admin or seller token is valid again after a restart. Brute-force lockouts reset on restart.
- Remediation direction: a persistent revocation table keyed by `jti` and a persistent lockout table. Not done here because it is a schema change.

**M-02. Admin session cookie is not marked Secure by default, and the deployment origin is HTTP.** Open.
- Where: `config.py:51` (`COOKIE_SECURE` default `false`), `config.py:76` (`ALLOWED_ORIGINS` includes an `http://` origin for the admin panel).
- Impact: over plain HTTP, the admin session cookie and the admin password are sent in cleartext.
- Remediation: put TLS in front of the admin panel, set `COOKIE_SECURE=true`, remove the `http://` origin. HSTS is sent only when the request is HTTPS or `X-Forwarded-Proto` says so (`main.py` middleware).

**M-03. Admin password fallback uses unsalted SHA-256.** Partial.
- Where: `config.py` `ADMIN_PASS_HASH`, `main.py` `verify_admin_credentials` (line 562). The PBKDF2 path is preferred when `ADMIN_PBKDF2_PASS_HASH` is set. The legacy path auto-upgrades the value in memory only, so the upgrade is lost on restart.
- Remediation: set `ADMIN_PBKDF2_PASS_HASH`, remove `ADMIN_PASS_HASH`, and rotate the admin password.

**M-04. Bot tokens stored in plaintext in the database.** Open.
- Where: `database/models.py:152` (`resellers.tg_bot_token`), `database/models.py:207` (`telegram_config.bot_token`).
- Remediation: encrypt at rest with a key from the environment, or store only a reference.

**M-05. Schema snapshot and live database in the project folder; the snapshot was not ignored.** Partial.
- Where: `backend/auth_gateway.sql` and `backend/auth_gateway.db`. `auth_gateway.sql` was not in `backend/.gitignore`. It is now (added in this pass). The snapshot also defines an `apns_config` table with a `p8_key` column (no live model uses it). Database backups are not automated.
- Remediation: rotate any APNs key that has been stored, keep backups outside the repository, and add a backup routine.

**M-06. Two schema definitions write to one database.** Open.
- Where: `main.py` (its own declarative models and `init_db`) and `database/models.py` (a second set, with its own `init_db`). The two drift. Before this pass, a fresh database lacked `system_config.safe_status`, the reseller columns, and `licenses.reseller_suspended`/`permission_error`.
- Remediation: one set of models and one migration path. In this pass the test fixture runs both and the reseller upgrades were made independent.

**M-07. Update packages and update links are not verified.** Open.
- Where: `AppUpdateChecker.swift` (opens `download_url` supplied by the server), `main.py` `version-check` and `admin_version_submit`. The defaults point to three different third-party repositories. `ZIPArchiveExtractor.swift` and `SecureZIPArchive.swift` do check paths, but the downloaded package itself is not signed or hashed against a trusted manifest.
- Remediation: a signed release manifest with SHA-256 for each artifact, verified before install. See RELEASE_SECURITY_CHECKLIST.md.

**M-08. Rate limiting is per process and in memory.** Open. Counters reset on restart and do not span multiple workers. Acceptable for a single process. Not sufficient if the service is scaled.

**M-09. CI: workflow token had write access, and third-party actions are pinned to major tags.** Partial.
- Where: `.github/workflows/build-unsigned-ipa.yml`. Fixed: `permissions: contents: read` and `persist-credentials: false`. Open: `actions/checkout@v4` and `actions/upload-artifact@v4` are pinned to tags, not commit SHAs.

### LOW

**L-01. No Content-Security-Policy on the HTML admin and seller pages.** Open. Other headers are set (`X-Content-Type-Options`, `X-Frame-Options: DENY`, `Referrer-Policy`, HSTS when HTTPS). A CSP needs the inline styles and scripts moved out or allow-listed first.

**L-02. Forwarded-IP headers are trusted when the TCP peer is loopback.** Open, depends on deployment. `main.py` `get_real_client_ip` (line 636) honours `CF-Connecting-IP`, `X-Forwarded-For` and `X-Real-IP` when the peer is `127.0.0.1` or `::1`. This is safe only if nothing except the local proxy can reach the port. That is not verified for this deployment.

### INFORMATIONAL (checked, found sound)

- **I-01. Seller key operations are scoped to the seller.** `routes/seller_routes.py:2046` and `:2122` filter by `License.seller_id == seller.id`, so the reviewed seller endpoints do not show an IDOR. Other seller endpoints were not all checked.
- **I-02. SQL parameterization.** Every raw `text()` statement in `main.py` uses bound parameters (`:now`, `:hwid`, `:lk`, `:lic_id`). No SQL was built by string concatenation of request data in the code reviewed. Not a full query review.
- **I-03. Keychain storage.** The session token, license key and expiry are stored with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (`ByteAuthService.swift`). Old UserDefaults copies are migrated and removed. Remaining UserDefaults keys (user name, login time) are not sensitive.
- **I-04. Archive extraction.** `ZIPArchiveExtractor.swift:268-302` and `SecureZIPArchive.swift:263-275` reject absolute paths and `..` components and check that the resolved path stays inside the destination root.

## Verification that was run

| Check | Result |
|---|---|
| `pytest tests` in backend (scratch venv, scratch DB) | 32 passed |
| `Tests/run_transport_policy_tests.sh` on the tree | OK |
| Same script on a copy with `http://` restored | fails as intended |
| `plistlib` parse of `Info.plist` after edit | OK |
| Live `.env` against the production validation rules | passes (names only printed) |
| Swift compile | **not run** (no Xcode on this host) |
| macOS workflow build | **not run** (requires a push and the GitHub runner) |

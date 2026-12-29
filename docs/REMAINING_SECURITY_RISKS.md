# Remaining Security Risks

Open items after this pass, in priority order. Each one says what decision or work it needs. Finding IDs match [SECURITY_AUDIT.md](SECURITY_AUDIT.md).

## Needs a decision from the owner

**H-07. Enrollment callback issues session tokens without caller authentication, and puts them in URLs** (`backend/routes/enroll.py:99-225`).
- Risk: a shared or resold license key can be bound to any device UDID by anyone who knows the key, and the resulting JWT appears in redirect URLs, the success page and the `compass://activate` link.
- Why it is open: Apple's OTA profile callback cannot carry caller credentials. The fix changes the enrollment protocol.
- Suggested direction: the callback stores the result under a random one-time code (short TTL, single use). The redirect carries only the code. The app exchanges the code for the token over HTTPS with a POST. This also removes the token from logs and history.
- Needed: approval of the protocol change, and a test device to run the OTA flow end to end.

**H-08. Stored and reflected HTML injection** (no escaping in `backend/main.py` or any `backend/routes/*.py`; examples in SECURITY_AUDIT.md).
- Risk: names, notes and query-string messages are inserted into HTML unescaped. A crafted link can run script in an admin's session, and a stored name can do the same for everyone who views it.
- Why it is open: about 20 render sites. A partial change would look complete and not be.
- Suggested direction: move the admin, seller and Telegram pages to Jinja2 templates with autoescape on, or wrap every interpolation in `html.escape`. Add a Content-Security-Policy once inline scripts and styles are moved out. Rebuild the admin pages once, rather than patching them one by one.
- Needed: a decision on template migration scope. This is the largest open item.

**H-09. The client's HMAC key is shared and recoverable** (`ByteAuthService.swift:39-51`, `CloudPatchService.swift:52-64`).
- Risk: the key is XOR-masked with one byte and is the same in every installed copy. Anyone with the binary can sign requests. The signature gives replay resistance for a short window only, and the replay cache is in memory.
- Why it is open: a real fix is a server-issued per-session or per-device secret, which changes the protocol and breaks installed builds. Rotation is covered in SECURITY_REMEDIATION.md.
- Suggested direction: derive a per-session key from the login challenge on the server, so the client never holds a long-lived signing key.
- Needed: protocol change approval, and a plan for installed builds during the transition.

**M-01. Session revocation and lockouts are in memory.**
- Risk: a logged-out token works again after a restart. Brute-force lockouts reset on restart.
- Suggested direction: a `revoked_tokens(jti, expires_at)` table and a `login_lockouts` table, checked on every admin and seller request.
- Needed: a schema change and a migration. Confirm the migration can run against the live database without a restart window.

**M-04. Bot tokens stored in plaintext in the database** (`database/models.py:152`, `:207`).
- Suggested direction: encrypt with a key from the environment (separate from the JWT key) and rotate the bot tokens.
- Needed: the key-management decision, and a rotation of the existing bot tokens with BotFather.

**M-07. Update packages and update links are unverified.**
- Risk: the app opens a server-supplied `download_url` and the code points at three different third-party repositories. Nothing checks a signature or hash of the package.
- Suggested direction: a signed release manifest with SHA-256 per artifact, fetched over HTTPS and verified before install. Pin the download host.
- Needed: a signing-key decision. The private key must live outside the app and the repository.

## Work that can be scheduled without a decision

**M-02. Admin panel over plain HTTP.** Needs TLS in front of the panel, `COOKIE_SECURE=true`, and removal of the `http://` origin. Depends on the TLS work in the release checklist.

**M-03. Admin password still has an unsalted SHA-256 fallback.** Set `ADMIN_PBKDF2_PASS_HASH`, remove `ADMIN_PASS_HASH`, rotate the admin password.

**M-05. Database and schema snapshot in the project folder.** `auth_gateway.sql` is now ignored. Still needed: backups outside the project folder, and a decision on whether the snapshot is needed at all. The snapshot defines an `apns_config` table with a `p8_key` column. Check whether any APNs key was ever stored there, and rotate it if so.

**M-06. Two schema definitions for one database.** `main.py` and `database/models.py` each define tables and migrations. This pass made the migration steps independent and made the test fixture run both. The models still drift. Merge them into one set.

**M-08. Rate limits are per process and in memory.** Acceptable for one process. Move to a shared store (Redis is already a config option, `REDIS_URL`) before running more than one worker.

**M-09 (remaining part). Third-party GitHub Actions are pinned to tags.** Pin `actions/checkout` and `actions/upload-artifact` to commit SHAs and let Dependabot update them.

**L-01. No Content-Security-Policy.** Part of H-08. Do not add a policy before the inline scripts are moved.

**L-02. Forwarded-IP headers are trusted from loopback.** Confirm that only the local reverse proxy can reach the port. If it is publicly reachable, set `TRUST_PROXY_HEADERS=false`.

## Not assessed for remediation

These were not reviewed for remediation, and no changes were made to them. This is not a finding that they are safe.

- `ThreeOneOSSix/exploit/`, `ThreeOneOSSix/kexploit/`, `ThreeOneOSSix/helpers/AntiDetection.m`, the `Hotd0g` shim and the sandbox-escape code. This is exploit and sandbox-bypass functionality, and improving it is outside the scope of this work.
- `backend/storage/patches/` (game-patch payloads delivered to customers). Not reviewed for integrity or distribution risk.
- Swift views, localization, and most of the helpers beyond authentication, transport, deep links, archive extraction and update checks.
- `credit_service.py`, `release_service.py`, `realtime.py`, `routes/admin_resellers.py`. Not reviewed in depth. Their authorization and data handling should be checked before the next release.
- Force-unwrap and memory-safety claims from the earlier `AUDIT_REPORT.md`. Not re-verified in this pass.
- The Swift code itself has not been compiled in this environment. See the release checklist.

## Things the owner should know

- The old `AUDIT_REPORT.md` claims about HTTPS and HMAC obfuscation do not describe the code as it stood at the start of this pass. That report should be corrected or replaced by SECURITY_AUDIT.md.
- Git history still contains the old secret defaults. Rewriting history does not undo exposure, so rotation is the real fix.
- "Not hackable" and "production ready" are not supported by this work. The fixes here close specific defects. They do not establish that the system has no other defects.

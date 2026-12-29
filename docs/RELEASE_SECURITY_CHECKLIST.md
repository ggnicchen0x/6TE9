# Release Security Checklist

Use this before tagging a build that contains the changes in [SECURITY_REMEDIATION.md](SECURITY_REMEDIATION.md). Each item is a yes/no check. "Not verified here" items must be completed on the release host or the macOS runner.

## A. Backend deployment

- [ ] `SECRET_KEY`, `HMAC_SECRET`, `ADMIN_API_KEY` are set in the host environment, each 32+ characters, each different from the old values in `config.py` history. (C-01)
- [ ] Old secret values are rotated, and the rotation effects in SECURITY_REMEDIATION.md step 1 are accepted or scheduled. (C-01, H-09)
- [ ] `ADMIN_USER` is set. `ADMIN_PBKDF2_PASS_HASH` is set. `ADMIN_PASS_HASH` is removed. (M-03)
- [ ] `ALLOW_LEGACY_ADMIN_API_KEY` is unset or `false`. (H-04)
- [ ] `TELEGRAM_WEBHOOK_SECRET` is set. Every admin and seller bot has been re-registered after the change. (C-02)
- [ ] `ALLOW_AUTO_DB_RECOVERY` is unset or `false`. (C-03)
- [ ] `ENVIRONMENT=production` on the host, so the fail-closed startup check runs. (C-01)
- [ ] TLS terminates on the API origin, and `https://fi7.bot-hosting.cloud:25037` (or the replacement host) answers. (H-02)
- [ ] `COOKIE_SECURE=true` is set once TLS is live. (M-02)
- [ ] `ALLOWED_ORIGINS` contains no `http://` entries. (M-02)
- [ ] A backup of `auth_gateway.db` exists outside the project folder, and was tested by restoring to a scratch location. (C-03, M-05)
- [ ] No `/api/v1/admin/wipe-all` call has been made against the live host. The endpoint is off by default. (H-05)
- [ ] Startup logs show no `[DB HEALTH]` critical line. If one appears, stop and inspect. Do not set `ALLOW_AUTO_DB_RECOVERY` to clear it. (C-03)

Backend tests, in a scratch environment (not against the live host):

```powershell
cd "C:\Users\admin\Documents\NEW IOS PRJ\backend"
python -m venv "$env:TEMP\compass-venv"
& "$env:TEMP\compass-venv\Scripts\python.exe" -m pip install -r requirements.txt pytest
& "$env:TEMP\compass-venv\Scripts\python.exe" -m pytest tests -q -p no:cacheprovider
```

Expected: 32 passed. The suite pins its own scratch database, so it does not write to `auth_gateway.db`.

## B. Client build (macOS runner)

- [ ] `CompassEndpoint.baseURLString` is `https://` and points at the live host. (H-02)
- [ ] `Info.plist` has no `NSExceptionAllowsInsecureHTTPLoads` and no `NSAllowsArbitraryLoads`. (H-02)
- [ ] `bash Tests/run_policy_tests.sh` passes. It includes the transport policy test. (H-02, H-03)
- [ ] Xcode build of scheme `Compass`, Release, iphoneos, succeeds. The Swift changes in `ByteAuthService.swift`, `CloudPatchService.swift` and `AppUpdateChecker.swift` have not been compiled in this environment. (Not verified here)
- [ ] Login works against the HTTPS host from a device on cellular and on Wi-Fi. (Not verified here)
- [ ] A `compass://activate?key=...&token=...` link with a bogus token does not log the device in. A valid link does. (H-03, Not verified here)
- [ ] Logout clears the Keychain items `byte_auth_token`, `byte_license_key` and `byte_license_expires`. (I-03)

## C. Bundle contents and signing

- [ ] The unsigned IPA contains no `.env`, no `*.db`, no `*.sql`, no `*.sqlite`, and no test fixtures. Check with `unzip -l` on the IPA. (M-05)
- [ ] `ThreeOneOSSix.entitlements` contains only `com.apple.security.application-groups`. No other entitlement was added. (Audit section 4)
- [ ] No string in the binary matches a value from the old `config.py` defaults or the admin password. Check with `strings` on the Compass binary, using only the names of the values, never printing them into the build log. (C-01, Not verified here)
- [ ] `dist/SHA256SUMS.txt` is regenerated for the IPA, and the file is attached to the release next to the IPA. (M-07)
- [ ] Release notes do not describe the exploit or game-patch components as audited or hardened. Those were out of scope for this pass.

## D. Update and download path

- [ ] The `download_url` the server returns for each release points at a host the owner controls. (M-07)
- [ ] A SHA-256 for the IPA is published on the release page and matches the artifact. (M-07)
- [ ] `ZIPArchiveExtractor` and `SecureZIPArchive` path checks are still in place. Changes to either file are reviewed. (I-04)

## E. CI

- [ ] `.github/workflows/build-unsigned-ipa.yml` has `permissions: contents: read` at the top level. (M-09)
- [ ] Checkout uses `persist-credentials: false`. (M-09)
- [ ] Third-party actions are pinned to commit SHAs. Not done in this pass. (M-09, Open)
- [ ] The artifact sentinel check still runs and passes. It is a presence check, not a security control. (Audit section 6)

## F. Sign-off

- [ ] Owner has reviewed REMAINING_SECURITY_RISKS.md and accepts each open item for this release, or has scheduled it.
- [ ] The release is not described to users or in marketing as "secure", "unhackable", or "audited" beyond what this checklist and the audit actually cover.

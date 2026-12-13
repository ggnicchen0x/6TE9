# Security Audit Report — Compass (3106)

**Date:** 2026-12-13
**Scope:** Full iOS client codebase, CI/CD pipeline, build configuration
**Methodology:** Manual source review against OWASP MASVS v2 / MASTG

---

## Executive Summary

The Compass iOS application underwent a comprehensive security audit covering authentication, data storage, networking, cryptography, build hardening, and CI/CD pipeline security. Critical vulnerabilities were identified and remediated, primarily around plaintext HTTP communication, duplicated cryptographic material, and an insecure URL activation handler.

---

## Findings and Remediations

### CRITICAL

| # | Finding | File(s) | Status |
|---|---------|---------|--------|
| C-1 | All API traffic used plaintext HTTP (`http://fi7.bot-hosting.cloud:25037`) — credentials, tokens, HMAC signatures, and license keys transmitted without TLS | ByteAuthService.swift, CloudPatchService.swift, AppUpdateChecker.swift | **Fixed** — Migrated to HTTPS via `SecureNetworkConfig.baseURL` (`https://ios.byteforce.shop`). TLS 1.2 minimum enforced. |
| C-2 | ATS exception explicitly allowed insecure HTTP loads to `fi7.bot-hosting.cloud` | Info.plist | **Fixed** — Removed `NSExceptionDomains` entry. Only `NSAllowsLocalNetworking` remains (required for WiFi file transfer). Domain migrated to `ios.byteforce.shop` with managed TLS. |
| C-3 | HMAC signing key duplicated across two files with identical XOR obfuscation — trivial to extract from either | ByteAuthService.swift, CloudPatchService.swift | **Fixed** — Consolidated into single `SecureNetworkConfig` module using CryptoKit `SymmetricKey`. Key decoded once, never stored as `String`. |

### HIGH

| # | Finding | File(s) | Status |
|---|---------|---------|--------|
| H-1 | URL activation handler (`compass://activate?token=...&key=...`) stored tokens directly in Keychain without server verification, bypassing challenge-response authentication | ByteAuthService.swift | **Fixed** — URL handler now validates scheme, sanitizes inputs (length + character class), and uses the standard `login()` flow with server-side challenge-response instead of direct token storage. |
| H-2 | `URLSession.shared` used for version checks with no security configuration | AppUpdateChecker.swift | **Fixed** — Replaced with `SecureNetworkConfig.secureSession` (TLS 1.2+, timeouts, no disk cache). |
| H-3 | Release build missing optimization and symbol stripping flags at target level | project.pbxproj | **Fixed** — Added `GCC_OPTIMIZATION_LEVEL=s`, `SWIFT_OPTIMIZATION_LEVEL=-O`, `DEAD_CODE_STRIPPING=YES`, `STRIP_INSTALLED_PRODUCT=YES`, `STRIP_SWIFT_SYMBOLS=YES` to Release target config. |

### MEDIUM

| # | Finding | File(s) | Status |
|---|---------|---------|--------|
| M-1 | No secret scanning in CI pipeline | build-unsigned-ipa.yml | **Fixed** — Added Gitleaks action step before build. |
| M-2 | CI build did not enforce Release optimization flags | build-unsigned-ipa.yml | **Fixed** — Build step now passes `-O`, `-Os`, `DEAD_CODE_STRIPPING`, `STRIP_*`, `SWIFT_COMPILATION_MODE=wholemodule`. |
| M-3 | IPA SHA256 checksum not persisted as artifact | build-unsigned-ipa.yml | **Fixed** — Checksum file now uploaded alongside IPA. |
| M-4 | Duplicate `hmacSHA256()` and `sha256Hex()` implementations across files | ByteAuthService.swift, CloudPatchService.swift | **Fixed** — Both now delegate to `SecureNetworkConfig` using CryptoKit. CommonCrypto removed from both files. |
| M-5 | P256 private key stored as `kSecClassGenericPassword` instead of Secure Enclave `kSecClassKey` | ByteAuthService.swift | **Noted** — Secure Enclave keys cannot be exported/backed up, which breaks sideloaded app reinstalls where the server has the old public key. Current Keychain storage with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` is acceptable for the distribution model. |
| M-6 | `UIFileSharingEnabled=true` exposes Documents directory in Files app | Info.plist | **Accepted** — Required for patch file import/export workflow. Sensitive data (Keychain items, auth tokens) is not stored in Documents. |

### LOW

| # | Finding | File(s) | Status |
|---|---------|---------|--------|
| L-1 | Login timestamp stored in `UserDefaults` | ByteAuthService.swift | **Accepted** — Non-sensitive metadata. Auth tokens stored in Keychain. |
| L-2 | Profile image stored unencrypted in Documents | ByteAuthService.swift | **Accepted** — User-selected decorative image, not sensitive. |
| L-3 | WiFi file transfer uses plain HTTP on LAN | WiFiShareServer.swift | **Accepted by design** — LAN-only, per-session random PIN with constant-time comparison, single-request connections, path traversal protection. HTTPS would require certificate management impractical for LAN file transfer. |
| L-4 | Username stored in `UserDefaults` | ByteAuthService.swift | **Accepted** — Display name only, not an authentication credential. |

---

## Architecture Changes

### SecureNetworkConfig (new)

Centralized module (`helpers/SecureNetworkConfig.swift`) providing:

- **Single base URL**: `https://ios.byteforce.shop` — single source of truth for all API endpoints, managed TLS via reverse proxy
- **Secure URLSession instances**: TLS 1.2 minimum, appropriate timeouts, no disk cache for auth session
- **HMAC signing**: CryptoKit `HMAC<SHA256>` with `SymmetricKey` — key material never exposed as `String`
- **SHA256 hashing**: CryptoKit `SHA256` replacing all `CC_SHA256` / CommonCrypto usage

### Files Modified

| File | Changes |
|------|---------|
| `helpers/SecureNetworkConfig.swift` | **New** — Centralized security configuration |
| `helpers/ByteAuthService.swift` | Removed embedded HMAC key, duplicate crypto functions, insecure HTTP URL. Hardened URL activation handler with input validation and server-side auth. Migrated to CryptoKit. |
| `helpers/CloudPatchService.swift` | Removed duplicate HMAC key and crypto functions. Delegates to SecureNetworkConfig. Migrated from CommonCrypto to CryptoKit. |
| `helpers/AppUpdateChecker.swift` | HTTPS URL, secure session instead of `URLSession.shared`. |
| `Info.plist` | Removed insecure HTTP ATS exception. Domain migrated from `fi7.bot-hosting.cloud:25037` to `ios.byteforce.shop`. |
| `ThreeOneOSSix.xcodeproj/project.pbxproj` | Added Release target hardening: optimization, dead code stripping, symbol stripping. |
| `.github/workflows/build-unsigned-ipa.yml` | Added Gitleaks secret scanning, Release build optimization flags, SHA256 checksum artifact. |

---

## Security Posture Summary

| Category | Before | After |
|----------|--------|-------|
| Transport | Plaintext HTTP | TLS 1.2+ (HTTPS) |
| ATS | Exception allowing insecure loads | Strict (local networking only) |
| HMAC key | Duplicated in 2 files as obfuscated String | Single CryptoKit SymmetricKey |
| Hashing | CommonCrypto CC_SHA256 | CryptoKit SHA256 |
| URL activation | Direct token storage | Server-validated login flow |
| Build optimization | Missing at target level | Full Release hardening |
| CI secret scanning | None | Gitleaks |
| IPA integrity | Checksum printed only | Checksum persisted as artifact |

---

## Preserved Functionality

Per specification requirements, the following were **not changed**:

- UI/UX design, color theme, branding
- Feature set (exploit, patch, WiFi share, gestalt editing)
- Application architecture and navigation structure
- URL scheme handling (compass://, threeoneossix://, threeoneosfive://)
- Keychain storage model (kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly)
- WiFi file transfer security model (LAN-only, PIN-based)
- Sideloaded distribution compatibility (unsigned IPA)
- Document type registrations and file sharing

---

## Recommendations for Future Work

1. **Certificate pinning**: Now that `ios.byteforce.shop` serves managed TLS, add `URLSessionDelegate` certificate pinning to `SecureNetworkConfig` for defense against MITM with rogue CA certificates.
3. **Token rotation**: Implement server-side token refresh on heartbeat validation responses to limit token lifetime exposure.
4. **Rate limiting**: Add client-side exponential backoff on failed login attempts to complement any server-side rate limiting.
5. **GitHub Actions hardening**: Pin action versions to full SHA hashes instead of version tags for supply chain protection.

#!/bin/bash
# Transport policy regression tests (static, no compilation required).
#
# Enforces: the Compass API origin is HTTPS only, no ATS cleartext exception
# exists, no arbitrary-loads switch exists, auth traffic uses an ephemeral
# URLSession, and deep links do not write credentials before server validation.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/ThreeOneOSSix"
PLIST="$SRC/Info.plist"
FAIL=0

fail() {
  echo "FAIL: $1" >&2
  FAIL=1
}

# 1. The single endpoint constant is HTTPS.
ENDPOINT_FILE="$SRC/helpers/ByteAuthService.swift"
if ! grep -qE 'static let baseURLString = "https://' "$SRC/helpers/CompassEndpoint.swift"; then
  fail "CompassEndpoint.baseURLString is not an https:// URL"
fi

# 2. No cleartext origin for any API host anywhere in the app sources.
if grep -rnE 'http://fi7\.bot-hosting\.cloud' "$SRC" --include='*.swift' >/dev/null 2>&1; then
  fail "cleartext http:// origin for fi7.bot-hosting.cloud found in Swift sources"
  grep -rnE 'http://fi7\.bot-hosting\.cloud' "$SRC" --include='*.swift' >&2 || true
fi

# 3. No ATS cleartext exception and no arbitrary-loads switch.
if grep -qE 'NSExceptionAllowsInsecureHTTPLoads' "$PLIST"; then
  fail "Info.plist allows insecure HTTP loads (NSExceptionAllowsInsecureHTTPLoads)"
fi
if grep -qE 'NSAllowsArbitraryLoads' "$PLIST"; then
  fail "Info.plist sets NSAllowsArbitraryLoads"
fi

# 4. Auth traffic uses an ephemeral session (no disk cache, cookies or credentials).
if ! grep -qE 'URLSessionConfiguration\.ephemeral' "$ENDPOINT_FILE"; then
  fail "ByteAuthService does not use URLSessionConfiguration.ephemeral"
fi

# 5. Auth and patch code never falls back to URLSession.shared.
for f in "$ENDPOINT_FILE" "$SRC/helpers/CloudPatchService.swift"; do
  if grep -qE 'URLSession\.shared' "$f"; then
    fail "$(basename "$f") uses URLSession.shared"
  fi
done

# 6. Deep-link activation validates with the server before persisting anything.
#    The persist calls must appear after the validate call inside handleActivationURL.
ACTIVATION_BLOCK="$(awk '/func handleActivationURL/{on=1} on{print} /func isPlausibleUDID|func saveUDIDToKeychain/{if(on){exit}}' "$ENDPOINT_FILE")"
if [[ -z "$ACTIVATION_BLOCK" ]]; then
  fail "handleActivationURL not found"
else
  VALIDATE_LINE=$(grep -n 'self.validate(token: token' <<<"$ACTIVATION_BLOCK" | head -1 | cut -d: -f1 || true)
  PERSIST_LINE=$(grep -n 'self.keychainWrite(Self.tokenKey' <<<"$ACTIVATION_BLOCK" | head -1 | cut -d: -f1 || true)
  if [[ -z "$VALIDATE_LINE" || -z "$PERSIST_LINE" ]]; then
    fail "handleActivationURL is missing the server validation or the persist step"
  elif (( PERSIST_LINE <= VALIDATE_LINE )); then
    fail "handleActivationURL persists the token before server validation"
  fi
  if ! grep -qE 'guard result\.valid else' <<<"$ACTIVATION_BLOCK"; then
    fail "handleActivationURL does not gate persistence on result.valid"
  fi
fi

if (( FAIL != 0 )); then
  exit 1
fi
echo "transport policy: OK"

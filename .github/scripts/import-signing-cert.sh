#!/usr/bin/env bash
# Imports a code-signing certificate into a temporary keychain on a GitHub-hosted macOS
# runner so codesign can use it: a Developer ID Application certificate, or the self-signed
# one from scripts/make-release-keys.sh.
#
# Only for throwaway CI machines: it marks a self-signed certificate as trusted for code
# signing on the whole machine, which build-app.sh's identity check needs.
#
# Inputs (environment): SIGNING_CERT_P12 (base64 of a .p12 with the certificate and its
# private key) and SIGNING_CERT_PASSWORD.
# Writes to $GITHUB_OUTPUT: `keychain` (delete it when done), `identity` (SHA-1 for codesign),
# and `developer_id` (true or false; only Developer ID builds can be notarized).

set -euo pipefail

: "${SIGNING_CERT_P12:?}" "${SIGNING_CERT_PASSWORD:?}"
TMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
KEYCHAIN="$TMP/signing.keychain-db"
KEYCHAIN_PASSWORD="$(uuidgen)"

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then echo "keychain=$KEYCHAIN" >> "$GITHUB_OUTPUT"; fi
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"

P12="$TMP/signing.p12"
CERT="$TMP/signing.pem"
trap 'rm -f "$P12" "$CERT"' EXIT
printf '%s' "$SIGNING_CERT_P12" | base64 --decode > "$P12"
security import "$P12" -k "$KEYCHAIN" -P "$SIGNING_CERT_PASSWORD" -T /usr/bin/codesign
# Lets codesign use the key without a UI prompt.
security set-key-partition-list -S apple-tool:,apple:,codesign: \
    -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" > /dev/null

# Prepend to the user search list; codesign only looks in keychains on it.
EXISTING=()
while IFS= read -r line; do
    line="${line#"${line%%[![:space:]]*}"}"
    EXISTING+=("${line//\"/}")
done < <(security list-keychains -d user)
security list-keychains -d user -s "$KEYCHAIN" ${EXISTING[@]+"${EXISTING[@]}"}

DEVELOPER_ID=true
IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" \
    | awk '/"Developer ID Application: / { print $2; exit }')"
if [[ -z "$IDENTITY" ]]; then
    DEVELOPER_ID=false
    security find-certificate -c "OpenDock Release" -p "$KEYCHAIN" > "$CERT" \
        || { echo "::error::the .p12 has neither a Developer ID Application nor an 'OpenDock Release' certificate"; exit 1; }
    sudo security add-trusted-cert -d -r trustRoot -p codeSign \
        -k /Library/Keychains/System.keychain "$CERT"
    IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" \
        | awk '/"OpenDock Release"/ { print $2; exit }')"
fi
if [[ -z "$IDENTITY" ]]; then
    echo "::error::the imported certificate isn't a valid code-signing identity"
    security find-identity -p codesigning "$KEYCHAIN"
    exit 1
fi
echo "Imported $(security find-identity -v -p codesigning "$KEYCHAIN" | awk -v id="$IDENTITY" '$2 == id')"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    {
        echo "identity=$IDENTITY"
        echo "developer_id=$DEVELOPER_ID"
    } >> "$GITHUB_OUTPUT"
fi

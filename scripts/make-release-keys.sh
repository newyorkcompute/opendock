#!/usr/bin/env bash
# Creates the keys a release needs when there's no Apple Developer ID. Run it once, on a Mac.
#
#   scripts/make-release-keys.sh              # writes the keys to ~/.opendock-release-keys
#   scripts/make-release-keys.sh --upload     # also saves them in the `release` environment (needs gh)
#   scripts/make-release-keys.sh --dir <dir>  # writes them somewhere else
#
#   SELF_SIGNED_CERT_P12       a self-signed code-signing certificate. Ad-hoc signatures change
#   SELF_SIGNED_CERT_PASSWORD  with every build, so macOS would forget Accessibility, Calendar,
#                              and other permissions on every update; this one stays the same.
#                              It doesn't satisfy Gatekeeper: only a Developer ID does.
#   SPARKLE_PRIVATE_KEY        signs updates. Installed copies only accept updates signed with it.
#
# Back the folder up somewhere private. If the Sparkle key is lost, installed copies can't
# update any more; if the certificate is lost, everyone has to allow permissions again. For
# the same reason this never overwrites existing keys: with --upload it sends those instead.

set -euo pipefail

DIR="$HOME/.opendock-release-keys"
REPO="newyorkcompute/opendock"
# Only release runs can read this environment's secrets. Any workflow can read repository secrets.
ENVIRONMENT="release"
UPLOAD=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --upload) UPLOAD=1; shift ;;
        --dir) DIR="${2:?--dir needs a path}"; shift 2 ;;
        -h|--help) sed -n '2,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
    esac
done

# macOS's own LibreSSL: `security import` can't read the .p12 files OpenSSL 3 writes by default.
OPENSSL=/usr/bin/openssl
NAMES=(SELF_SIGNED_CERT_P12 SELF_SIGNED_CERT_PASSWORD SPARKLE_PRIVATE_KEY)

if [[ "$UPLOAD" == 1 ]]; then
    gh auth status > /dev/null || { echo "sign in with 'gh auth login' first" >&2; exit 1; }
fi

if [[ -e "$DIR" ]]; then
    for name in "${NAMES[@]}"; do
        [[ -s "$DIR/$name" ]] \
            || { echo "$DIR exists but has no $name; move it away, or pass --dir" >&2; exit 1; }
    done
    echo "▸ using the keys already in $DIR"
else
    umask 077
    mkdir -p "$(dirname "$DIR")"
    WORK="$(mktemp -d "$DIR.XXXXXX")"
    PRIVATE_WORK="$(mktemp -d)"
    trap 'rm -rf "$WORK" "$PRIVATE_WORK"' EXIT

    echo "▸ creating the signing certificate"
    cat > "$PRIVATE_WORK/cert.cnf" <<'CNF'
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = OpenDock Release
[extensions]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
    "$OPENSSL" req -x509 -newkey rsa:2048 -sha256 -days 7300 -nodes \
        -config "$PRIVATE_WORK/cert.cnf" \
        -keyout "$PRIVATE_WORK/key.pem" -out "$PRIVATE_WORK/cert.pem" 2> /dev/null
    "$OPENSSL" rand -hex 24 > "$WORK/SELF_SIGNED_CERT_PASSWORD"
    "$OPENSSL" pkcs12 -export -name "OpenDock Release" \
        -inkey "$PRIVATE_WORK/key.pem" -in "$PRIVATE_WORK/cert.pem" \
        -passout "file:$WORK/SELF_SIGNED_CERT_PASSWORD" -out "$PRIVATE_WORK/cert.p12"
    base64 < "$PRIVATE_WORK/cert.p12" | tr -d '\n' > "$WORK/SELF_SIGNED_CERT_P12"

    echo "▸ creating the Sparkle update key"
    # An Ed25519 private key is a random 32-byte seed, which is what `generate_keys -x` exports.
    "$OPENSSL" rand -base64 32 > "$WORK/SPARKLE_PRIVATE_KEY"

    mv "$WORK" "$DIR"
    echo "✓ keys written to $DIR"
fi

if [[ "$UPLOAD" == 1 ]]; then
    for name in "${NAMES[@]}"; do
        tr -d '\n' < "$DIR/$name" | gh secret set "$name" --repo "$REPO" --env "$ENVIRONMENT"
    done
    echo "✓ secrets saved in the $ENVIRONMENT environment on $REPO"
else
    echo "Next: scripts/make-release-keys.sh --upload saves them in the $ENVIRONMENT environment on $REPO."
fi
echo "Back up $DIR somewhere private, and never commit it."

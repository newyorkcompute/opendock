#!/usr/bin/env bash
# Prints the text of a GitHub Release.
#
#   scripts/release-notes.sh <version> <dist-dir>
#
#   GITHUB_REPOSITORY  owner/name, for the verification command.
#   PRERELEASE         "true" for a version with a suffix, like 0.2.0-beta.1.
#   NOTARIZED          "true" when Apple notarized the build.
#
# .github/release-notes/v<version>.md, when there is one, says what's in the release.

set -euo pipefail

VERSION="${1:?usage: release-notes.sh <version> <dist-dir>}"
DIST="${2:?usage: release-notes.sh <version> <dist-dir>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${GITHUB_REPOSITORY:-newyorkcompute/opendock}"
ZIP="OpenDock-$VERSION.zip"
WRITTEN="$ROOT/.github/release-notes/v$VERSION.md"
SHA="$(cut -d' ' -f1 "$DIST/$ZIP.sha256")"

echo "OpenDock by New York Compute is an open-source custom Dock for macOS, with live widgets."
echo
if [[ -f "$WRITTEN" ]]; then
    cat "$WRITTEN"
    echo
fi
echo "## Install"
echo
echo "Download \`$ZIP\`, unzip it, and move \`OpenDock.app\` to \`/Applications\`."
echo "Requires macOS 15 or later; universal (Apple silicon and Intel)."
echo
if [[ "${NOTARIZED:-}" != true ]]; then
    cat <<'EOF'
> [!IMPORTANT]
> This build is not notarized by Apple, so macOS blocks it on first launch.
> Open it once and click **Done** in the warning, not the blue **Move to Trash**. Then click
> **Open Anyway** in **System Settings > Privacy & Security**, click **Open Anyway** again in
> the second warning, and use Touch ID or an administrator's password. Or run:
>
> ```sh
> xattr -dr com.apple.quarantine /Applications/OpenDock.app
> ```

EOF
fi
if [[ -f "$DIST/appcast.xml" ]]; then
    # Installed copies read the feed of the latest full release (SUFeedURL).
    if [[ "${PRERELEASE:-}" == true ]]; then
        echo "This is a pre-release. You'll be offered the next full release as an update, but not other pre-releases. Until the first full release is out, **Check for Updates…** won't work."
    else
        echo "Installed copies are offered this update by themselves, or from the menu bar with **Check for Updates…**."
    fi
    echo
fi
echo "SHA-256: \`$SHA\`"
echo
echo "Verify the zip was built by this repo's CI: \`gh attestation verify $ZIP --repo $REPO\`"

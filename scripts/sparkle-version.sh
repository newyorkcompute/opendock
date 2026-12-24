#!/usr/bin/env bash
# Prints the Sparkle version Package.swift depends on, so scripts and the Xcode project
# don't repeat it.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="$(sed -nE 's|.*sparkle-project/Sparkle", exact: "([0-9.]+)".*|\1|p' "$ROOT/Package.swift")"
[[ -n "$VERSION" ]] || { echo "no exact Sparkle version in Package.swift" >&2; exit 1; }
echo "$VERSION"

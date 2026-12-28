#!/usr/bin/env bash
# Prints the tag that a change releases, or nothing when it releases nothing.
#
#   scripts/release-tag.sh <base-commit> [<head-commit>]
#
# A change releases a version by adding .github/release-notes/v<version>.md. Editing notes that
# are already there releases nothing. Fails when the change can't be released: a bad version,
# two versions at once, or one that isn't newer than every version so far.

set -euo pipefail

BASE="${1:?usage: release-tag.sh <base-commit> [<head-commit>]}"
HEAD="$(git rev-parse --verify "${2:-HEAD}^{commit}")"

fail() {
    echo "::error::$1" >&2
    exit 1
}

# --no-renames, so notes moved to a new version count as added.
ADDED="$(git diff --no-renames --diff-filter=A --name-only "$BASE" "$HEAD" -- .github/release-notes/)"
[[ -n "$ADDED" ]] || exit 0
[[ "$ADDED" != *$'\n'* ]] || fail "add the notes of one version at a time, not: ${ADDED//$'\n'/, }"

TAG="${ADDED#.github/release-notes/}"
# The same versions as release.yml, which checks the version again.
[[ "$TAG" =~ ^(v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?)\.md$ ]] \
    || fail "'$ADDED' isn't named after a version, like v1.2.3.md or v1.2.3-beta.1.md"
TAG="${BASH_REMATCH[1]}"

if TAGGED="$(git rev-parse --verify --quiet "refs/tags/$TAG^{commit}")"; then
    # The same change again, after a failed or repeated run.
    [[ "$TAGGED" == "$HEAD" ]] || fail "$TAG is already released"
    echo "$TAG"
    exit 0
fi

# `sort -V` puts ~ before everything, so v1.2.3-beta.1 comes before v1.2.3.
NEWEST="$({ git tag --list 'v[0-9]*'; echo "$TAG"; } | tr - '~' | LC_ALL=C sort -V | tail -1 | tr '~' -)"
[[ "$NEWEST" == "$TAG" ]] || fail "$TAG isn't newer than $NEWEST"
echo "$TAG"

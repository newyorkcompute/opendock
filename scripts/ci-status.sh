#!/usr/bin/env bash
# Says in a few lines how GitHub's checks went for a pull request, branch or commit, and
# what broke. Needs the GitHub CLI, signed in.
#
#   scripts/ci-status.sh             # the commit checked out here
#   scripts/ci-status.sh 123         # pull request 123
#   scripts/ci-status.sh <branch or commit>
#
# GitHub sometimes has no free Mac. It then cancels the job after 15 minutes without running
# anything and shows it as failed or cancelled, like a real failure. This tells them apart.
#
# Exit status: 0 all checks passed, 1 a check failed or was stopped, 2 some haven't finished
# (or none exist yet), 3 nothing failed, but a job never got a machine, 4 GitHub can't be read.

set -euo pipefail

ERROR_LINES=15   # per failed job
[[ "${1:-}" != -h && "${1:-}" != --help ]] || { sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

cd "$(dirname "${BASH_SOURCE[0]}")/.."
command -v gh > /dev/null || { echo "needs the GitHub CLI (gh)" >&2; exit 4; }
# From the remote, whatever its form (https, ssh, a proxy), so that no GraphQL call is needed.
REPO="$(git remote get-url origin | sed -E 's|\.git/?$||; s|.*[/:]([^/:]+/[^/:]+)$|\1|')"
api() { gh api "repos/$REPO/$1" "${@:2}" || { echo "couldn't read $1 from GitHub" >&2; exit 4; }; }

REF="${1:-$(git rev-parse HEAD)}"
if [[ "$REF" =~ ^#?[0-9]{1,6}$ ]]; then
    SHA="$(api "pulls/${REF#\#}" --jq .head.sha)"
else
    SHA="$(api "commits/$REF" --jq .sha)"
fi

# id, app, status, conclusion, started, finished, name; "-" for a missing value, because read
# merges empty tab-separated fields.
CHECKS="$(api "commits/$SHA/check-runs?per_page=100" --jq '.check_runs[]
    | [.id, .app.slug, .status, .conclusion // "-", .started_at // "-", .completed_at // "-", .name] | @tsv')"
echo "$REPO ${SHA:0:7}"
[[ -n "$CHECKS" ]] || { echo "  no checks yet"; exit 2; }

FAILED=0 PENDING=0 NO_MACHINE=0

# The failed steps, and the lines of the log that say why.
explain_failure() {
    local steps
    steps="$(api "actions/jobs/$1" --jq '[.steps[] | select(.conclusion == "failure") | .name] | join(", ")')"
    [[ -z "$steps" ]] || echo "    failed step: $steps"
    # Logs start each line with a timestamp. A missing log isn't worth stopping for.
    { gh api "repos/$REPO/actions/jobs/$1/logs" 2> /dev/null || true; } \
        | sed -E $'s/^[0-9T:.-]+Z //; s/\x1b\\[[0-9;]*m//g' \
        | { grep -E '(^|[^[:alnum:]])error: |^##\[error\]|^✘|recorded an issue' || true; } \
        | awk '!seen[$0]++' | head -n "$ERROR_LINES" | cut -c1-300 | sed 's/^/    /'
}

while IFS=$'\t' read -r id app status conclusion started finished name; do
    if [[ "$status" != completed ]]; then
        PENDING=1
        echo "… $name: $status since $started"
        continue
    fi
    case "$conclusion" in
        success | skipped | neutral)
            echo "✓ $name: $conclusion"
            continue
            ;;
    esac
    if [[ "$app" == github-actions ]]; then
        read -r run steps < <(api "actions/jobs/$id" --jq '"\(.run_id) \(.steps | length)"')
        notes=""
        if [[ "$steps" == 0 ]]; then notes="$(api "check-runs/$id/annotations" --jq '.[].message')"; fi
        if [[ "$notes" == *"not acquired by Runner"* ]]; then
            NO_MACHINE=1
            echo "– $name: never ran, GitHub had no free machine. The code wasn't tested."
            echo "    try again: gh api -X POST repos/$REPO/actions/runs/$run/rerun-failed-jobs"
            continue
        fi
    fi
    FAILED=1
    echo "✘ $name: $conclusion at $finished"
    if [[ "$app" == github-actions && "$conclusion" == failure ]]; then explain_failure "$id"; fi
done <<< "$CHECKS"

if [[ "$FAILED" == 1 ]]; then exit 1; fi
if [[ "$PENDING" == 1 ]]; then exit 2; fi
if [[ "$NO_MACHINE" == 1 ]]; then exit 3; fi

#!/usr/bin/env bash
# Gives every tracked file a modification time computed from its contents.
#
# A fresh checkout stamps every file with the current time, so the compiler sees all of them
# as changed and recompiles everything, even with .build restored from a cache. With these
# times, only files whose contents changed since the cached build look changed.

set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

python3 - <<'PY'
import os
import subprocess

listing = subprocess.run(["git", "ls-files", "--stage", "-z"], check=True, capture_output=True).stdout
count = 0
for entry in listing.split(b"\0"):
    if not entry:
        continue
    info, path = entry.split(b"\t", 1)
    mode, blob, _ = info.split(b" ")
    if mode == b"120000" or mode == b"160000":  # symlinks and submodules
        continue
    # Between 2001 and 2010, so no source ever looks newer than the build that used it.
    mtime = 1_000_000_000 + int(blob[:7], 16)
    os.utime(path, (mtime, mtime))
    count += 1
print(f"Set {count} modification times")
PY

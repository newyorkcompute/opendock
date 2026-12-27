#!/usr/bin/env bash
# Runs Swift in Docker, for lint and the portable tests on Linux machines without a Swift
# toolchain (cloud agents, mostly). The full build and test suite still need a Mac.
#
#   scripts/docker-swift.sh format lint …   # any swift command, run in the repo root
#   scripts/docker-swift.sh --portable-tests [swift test options]
#
# --portable-tests runs DockCoreTests and ScriptedWidgetTests, whose modules use only
# Foundation. The package it builds lives in .build-linux (ignored by git) and links to the
# sources, so later runs are incremental. The tests that need JavaScriptCore are left out.
#
# Starts dockerd if it isn't running and this user is root, and downloads the image (about
# 1.2 GB) the first time.
#
# Environment:
#   OPENDOCK_SWIFT_IMAGE  image to use (default: Docker Hub's swift:6.2, from Google's mirror)
#   OPENDOCK_RANDOM_CASES how many cases each random test tries, for a longer search

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${OPENDOCK_SWIFT_IMAGE:-mirror.gcr.io/library/swift:6.2}"
PULL_TIMEOUT=240   # seconds; a pull normally takes one minute, and a stalled one never ends

if [[ "$(uname)" != Linux ]]; then
    echo "scripts/docker-swift.sh is for Linux; on a Mac, use Xcode's swift" >&2
    exit 1
fi
command -v docker > /dev/null || { echo "neither swift nor docker is installed" >&2; exit 1; }

start_docker() {
    docker info > /dev/null 2>&1 && return
    if [[ "$(id -u)" != 0 ]] || ! command -v dockerd > /dev/null; then
        echo "can't reach Docker; start it and try again" >&2
        return 1
    fi
    if ! pgrep -x dockerd > /dev/null; then
        echo "▸ starting dockerd" >&2
        # Left by a dockerd that was killed; the number may belong to another process now.
        rm -f /var/run/docker.pid
        # 9>&- so the daemon doesn't keep holding the setup lock.
        nohup dockerd > "${TMPDIR:-/tmp}/dockerd.log" 2>&1 9>&- &
    fi
    for _ in {1..60}; do
        docker info > /dev/null 2>&1 && return
        sleep 0.5
    done
    echo "dockerd didn't start; see ${TMPDIR:-/tmp}/dockerd.log" >&2
    return 1
}

pull_image() {
    docker image inspect "$IMAGE" > /dev/null 2>&1 && return
    echo "▸ downloading $IMAGE (once, about a minute)" >&2
    local attempt
    for attempt in 1 2 3; do
        timeout "$PULL_TIMEOUT" docker pull -q "$IMAGE" >&2 && return
        echo "download attempt $attempt failed or stalled" >&2
    done
    return 1
}

# Lint and tests may start at the same time; only one of them does the setup.
exec 9> "${TMPDIR:-/tmp}/opendock-docker-swift-$(id -u).lock"
flock 9
start_docker
pull_image
flock -u 9

# The repo keeps its path, so file names in errors are the real ones.
swift_in_docker() {
    local dir="$1"
    shift
    docker run --rm --init --user "$(id -u):$(id -g)" -e HOME=/tmp -e OPENDOCK_RANDOM_CASES \
        -v "$ROOT:$ROOT" -w "$dir" "$IMAGE" swift "$@"
}

if [[ "${1:-}" != --portable-tests ]]; then
    swift_in_docker "$ROOT" "$@"
    exit
fi
shift

# Writes stdin to a file, leaving the file alone when nothing changed, so that SwiftPM
# doesn't rebuild.
write() {
    mkdir -p "$(dirname "$1")"
    cat > "$1.new"
    if cmp -s "$1.new" "$1"; then rm "$1.new"; else mv "$1.new" "$1"; fi
}

PACKAGE="$ROOT/.build-linux/package"
mkdir -p "$PACKAGE/Sources" "$PACKAGE/Tests"
for path in Sources/DockCore Sources/ScriptedWidgetRuntime Tests/DockCoreTests Tests/ScriptedWidgetTests \
    Tests/RandomInputs     Examples docs; do
    ln -sfn "$ROOT/$path" "$PACKAGE/$path"
done

write "$PACKAGE/Package.swift" <<'SWIFT'
// swift-tools-version: 6.2
// Written by scripts/docker-swift.sh.
import PackageDescription

// Stands in for the few Apple APIs the portable modules use. Imported into every file, so the
// sources need no `#if os(Linux)`.
let shims: [Target.Dependency] = ["os", "CoreGraphics"]
let settings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .unsafeFlags(["-Xfrontend", "-import-module", "-Xfrontend", "CoreGraphics"]),
]
let package = Package(
    name: "OpenDockPortable",
    targets: [
        .target(name: "os"),
        .target(name: "CoreGraphics"),
        .target(name: "DockCore", dependencies: shims, swiftSettings: settings),
        .target(name: "ScriptedWidgetRuntime", dependencies: ["DockCore"] + shims, swiftSettings: settings),
        .target(name: "RandomInputs", dependencies: shims, path: "Tests/RandomInputs", swiftSettings: settings),
        .testTarget(
            name: "DockCoreTests", dependencies: ["DockCore", "RandomInputs"] + shims, swiftSettings: settings),
        .testTarget(
            name: "ScriptedWidgetTests", dependencies: ["DockCore", "ScriptedWidgetRuntime", "RandomInputs"] + shims,
            swiftSettings: settings),
    ]
)
SWIFT
write "$PACKAGE/Sources/os/Logger.swift" <<'SWIFT'
public struct OSLogMessage: ExpressibleByStringInterpolation {
    public struct StringInterpolation: StringInterpolationProtocol {
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) {}
        public mutating func appendInterpolation<T>(_ value: T, privacy: OSLogPrivacy = .auto) {}
    }
    public init(stringLiteral value: String) {}
    public init(stringInterpolation: StringInterpolation) {}
}
public enum OSLogPrivacy { case auto, `public`, `private` }
public struct Logger: Sendable {
    public init(subsystem: String, category: String) {}
    public func debug(_ message: OSLogMessage) {}
    public func info(_ message: OSLogMessage) {}
    public func notice(_ message: OSLogMessage) {}
    public func warning(_ message: OSLogMessage) {}
    public func error(_ message: OSLogMessage) {}
    public func fault(_ message: OSLogMessage) {}
}
SWIFT
# Foundation on Linux has the geometry types, but keeps networking apart and has no
# Core Foundation type IDs.
write "$PACKAGE/Sources/CoreGraphics/CoreFoundation.swift" <<'SWIFT'
@_exported import Foundation
@_exported import FoundationNetworking

public func CFBooleanGetTypeID() -> Int { 1 }
public func CFGetTypeID(_ number: NSNumber) -> Int { String(cString: number.objCType) == "c" ? 1 : 0 }
SWIFT

# Tests that only pass on a Mac: one looks for the apps every Mac has, the other relies on
# APFS counting a folder's files in its link count.
MAC_ONLY=(firstRunHasWidgetsAndAtLeastOneApp entryCountGoesUpWithEachEntry)
echo "▸ swift test (DockCoreTests and ScriptedWidgetTests, without ${MAC_ONLY[*]})"
SKIP=()
for test in "${MAC_ONLY[@]}"; do SKIP+=(--skip "$test"); done
swift_in_docker "$PACKAGE" test --quiet --disable-xctest "${SKIP[@]}" "$@"

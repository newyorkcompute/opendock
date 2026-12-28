# AGENTS.md

Instructions for coding agents working on OpenDock, a native macOS dock that runs as a menu
bar app. [CONTRIBUTING.md](CONTRIBUTING.md) is the full guide for humans; if the two
disagree, CONTRIBUTING wins.

## Layout

OpenDock is a pure Swift Package. `Package.swift` is the source of truth; the only Xcode
project is the one `make xcodeproj` generates from `App/project.yml`, and it's git-ignored.
Don't commit a generated project or add an Xcode project of your own.

| Path | What's there |
| --- | --- |
| `Sources/DockCore` | Models, profiles, geometry, and persistence (`DockStorage`, `DockStore`). No UI. |
| `Sources/SystemServices` | Wrappers over macOS APIs: running apps, launching, icons, power, EventKit, hot keys, hiding Apple's Dock. |
| `Sources/DockWidgetKit` | The `DockWidget` protocol, `WidgetRegistry`, shared tile views, environment values. |
| `Sources/Widgets/*` | One target per built-in widget (`ClockWidget`, `TimerWidgets`, and so on), plus `BuiltInWidgets`, the list of them. `docs/widgets.md` and the README's Widgets table cover every widget; tests check both. |
| `Sources/ScriptedWidgetRuntime` | Scripted (JavaScript) widgets: manifest and package loading, the tile description, limits, and the JavaScriptCore engine (`ScriptedWidgetEngine`, an actor). No UI; nonisolated like `DockCore`. |
| `Sources/Widgets/ScriptedWidgets` | The `Scripted Widget` host: the tile that draws a `ScriptedTile`, the settings view built from a manifest, and the library that scans the Widgets folder. |
| `Examples/Widgets` | Sample scripted widgets. `hello` and `github-stars` are loaded by the tests. |
| `Sources/DockShell` | The dock panel: `DockPanel`, `DockController` (frame math, auto-hide, magnification), views, drag and drop. |
| `App/OpenDock` | The `@main` menu bar app, the AppKit-hosted Settings window, and menus. |
| `App/Resources` | `Info.plist`, entitlements, app icon. |
| `App/project.yml` | XcodeGen spec for the generated `App/OpenDock.xcodeproj`. Mirrors the upcoming features and main-actor default isolation from `Package.swift`; new modules go in `Package.swift`'s `appModules` only. |
| `Tests/DockCoreTests`, `Tests/SystemServicesTests`, `Tests/WidgetTests`, `Tests/ScriptedWidgetTests`, `Tests/DockShellTests` | Unit tests. `WidgetTests` also checks `docs/widgets.md` against the widget schemas. `ScriptedWidgetTests` covers the runtime; the tests that run JavaScript sit behind `#if canImport(JavaScriptCore)`. |
| `.agents/skills` | Third-party design and Swift skills for coding agents, linked from `.claude/skills`. See [Motion](#motion). |
| `scripts/` | `build-app.sh` wraps the SwiftPM binary into `build/OpenDock.app`. `docker-swift.sh` runs lint and the portable tests on Linux. |

## Commands

Building needs macOS with Xcode 26 or later (Swift 6.2+, macOS 26 SDK).

| Command | What it does |
| --- | --- |
| `make build` | Debug build and `.app` bundle |
| `make run` | Debug build, then (re)launch the app |
| `make test` | Unit tests (`swift test`) |
| `make test-linux` | `DockCoreTests` and `ScriptedWidgetTests` in Docker, for machines without a Mac |
| `make widget-docs` | Regenerate the settings tables in `docs/widgets.md` from the widget schemas |
| `make release-native` | Optimized (`-O`) build and bundle for this Mac's architecture |
| `make format` | Format Swift sources in place (swift-format, per `.swift-format`) |
| `make lint` | Check formatting and lint rules, as CI does |
| `make lint-scripts` | Check shell scripts and workflows (needs shellcheck and actionlint) |
| `make coverage` | Unit tests plus line coverage per module; CI enforces the minimums in `scripts/coverage.py` |
| `make xcodeproj` | Generate `App/OpenDock.xcodeproj` with XcodeGen (contributor convenience; only the weekly Xcode 27 workflow builds it) |

Before you open or update a PR, run `make format`, `make lint`, `make test`, and
`make release-native`, and make sure none of them adds warnings. CI also builds with `-O`, and some compiler crashes only show up there.

Without a Mac, run `make format`, `make lint` and `make test-linux` before each push. They run
Swift in Docker, start Docker if needed, and download its image the first time. They cover
about two thirds of the tests, but not AppKit, SwiftUI or JavaScriptCore code, which needs CI
or a Mac. Don't set up a Swift toolchain or a scratch package by hand.

If several agents share a checkout, give each its own build directory
(`swift build --scratch-path .build-<name>`, same for `swift test`) and its own set of files.

App logs: `log stream --predicate 'subsystem == "com.newyorkcompute.opendock"' --level debug`

## Rules

- **Concurrency:** everything compiles under Swift 6 strict concurrency. UI targets
  (`DockWidgetKit`, `DockShell`, `Widgets/*`, `OpenDock`) use `.defaultIsolation(MainActor.self)`.
  `DockCore` and `SystemServices` don't, so mark UI-facing types there `@MainActor` explicitly.
  Nonisolated async functions run on their caller's actor, so mark ones that do real work
  (decoding, file or process I/O) `@concurrent`. Guard shared state with `Mutex`, not `NSLock`
  and `@unchecked Sendable`.
- **Observation:** `@Observable` only. No `ObservableObject`, `@Published`, or Combine.
- **Effects:** no `onChange`, `onAppear`, `onDisappear`, `onReceive`, or `task` without a
  `// effect: why` comment above it; `make lint` checks. First try to compute the value, or to do
  the work in the action or binding that causes it. For polling in a tile, use `.whileDockIsVisible`.
- **Tests:** Swift Testing only (`import Testing`, `@Suite`, `@Test`, `#expect`), never XCTest.
  Put logic that doesn't need a screen in `DockCore` so it can be tested.
- **Persistence:** change the layout and settings only through `DockStore` methods;
  `store.document` is `private(set)`. `dock.json` is versioned with tolerant decoding: add
  fields with defaults, never rename or remove them.
- **Widget IDs:** never rename a widget type ID (`BuiltInWidgetID.*`,
 `com.newyorkcompute.opendock.widget.*`). They're stored in users' `dock.json` files.
- **Widget settings:** every key a widget reads is declared in its `settingsSchema`
 (`WidgetSettingKey`: name, type, default, description), and read through the key
 (`key.value(in:)`, `key.boolValue(in:)`). Don't rename keys either. New built-in widgets go
 in `BuiltInWidgets.all`; then run `make widget-docs` and commit `docs/widgets.md`.
- **Generic classes in UI targets** need an explicit, empty, nonisolated `deinit {}`, like
  `DockHostingView` in `Sources/DockShell/DockPanel.swift`. Under main-actor default isolation
  the implicit deinit is isolated, and Swift 6.3.3 segfaults on it with `-O`. `isolated deinit`
  crashes the same way. Only `-O` builds catch this.
- **macOS 26 APIs:** the deployment target is macOS 15. Put Liquid Glass and any other
  macOS 26 API behind `if #available(macOS 26, *)`, with a frosted-material fallback.

CONTRIBUTING's [code conventions](CONTRIBUTING.md#code-conventions) cover the rest.

## Motion

`.agents/skills` holds Emil Kowalski's animation and design skills. Use `emil-design-eng` to add
an animation and `improve-animations` to review one. They're written mostly for the web, so
translate them, and follow this file where they differ:

- **Match Apple's Dock first.** Where its behavior is known (magnification's 130 ms ease-in-out,
  the launch bounce, sliding on and off screen), keep it, even if a skill suggests otherwise.
- **Curves:** the skills' strong `--ease-out` is `Animation.dockEaseOut(duration:)`, for things
  that arrive or leave. Never ease in. Reuse the named animations (`.dockMagnify`,
  `.dockRunningApps`, `.dockProfileSwap`, `.dockDropGap`) before adding one.
- **Length:** under 300 ms. Hovering never waits for an animation.
- **Interruption:** start from where things are now. Don't reset a frame or opacity that's still
  animating.
- **Reduce Motion:** `.animationRespectingReduceMotion` in views, `animateIfMotionAllowed` in
  `DockController`.
- **Cost:** hovering lays the row out on every pointer move. Don't add animated layout or
  per-frame state to it, and don't put a `scaleEffect` on a widget tile: even at 1 it can shift
  the tile's text by a pixel.

## Cursor and pstack

`.cursor/settings.json` enables the pstack plugin for Cursor. Its skills cover how to work
(reproduce first, keep changes small, verify); this file covers what's specific to OpenDock.
When a pstack skill asks for the repo's checks, run the ones under [Commands](#commands).

## Releases

Merging a pull request that adds `.github/release-notes/v<version>.md` publishes that version to
everyone, with no further approval ([RELEASING.md](RELEASING.md)). Add one only when asked for a
release, in a pull request of its own, and don't merge it unless a maintainer says to release
that version.

## Pull requests

Fill in [the PR template](.github/PULL_REQUEST_TEMPLATE.md) and follow
[AI-assisted contributions](CONTRIBUTING.md#ai-assisted-contributions). A human is responsible
for every PR. Don't tick checklist boxes for them, and don't claim manual testing that didn't
happen: unit tests and CI can't run the dock, so say what still needs testing on a real Mac.

To see how CI went, run `scripts/ci-status.sh <PR number>`. It prints what broke, and says when a
job never ran because GitHub had no free Mac: that isn't a problem with the code, so re-run the
job with the command it prints instead of pushing again.

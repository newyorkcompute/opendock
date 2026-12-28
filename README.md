<div align="center">

<img src="docs/assets/app-icon.png" width="128" height="128" alt="OpenDock app icon">

# OpenDock by New York Compute

**An open-source custom Dock for macOS, with live widgets.**

[![CI](https://github.com/newyorkcompute/opendock/actions/workflows/ci.yml/badge.svg)](https://github.com/newyorkcompute/opendock/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/newyorkcompute/opendock?include_prereleases&label=release)](https://github.com/newyorkcompute/opendock/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black?logo=apple)
![Swift 6.2+](https://img.shields.io/badge/Swift-6.2%2B-F05138?logo=swift&logoColor=white)

[Install](#install) · [Features](#features) · [Widgets](#widgets) · [Build and run](#build-and-run) ·
[Writing a widget](#writing-a-widget) · [Contributing](#contributing)

</div>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/assets/dock-magnification.png">
    <img src="docs/assets/dock-magnification.gif" alt="The OpenDock dock. As the pointer moves along it, icons magnify with a smooth falloff, push their neighbors aside, and show a name label above the hovered item. The dock holds Finder, Safari, Mail, Messages, and Music, then the Weather, Clock, and Stocks widgets, a Downloads folder, and the Trash.">
  </picture>
</p>

OpenDock is a floating dock for the bottom or side of your screen. It holds your apps and folders
like Apple's Dock, plus small live widgets for things like the weather, your next meeting, or
what's playing. Keep it beside Apple's Dock, or have it hide Apple's while it runs.

- **See things at a glance.** 17 built-in widgets, and you can write your own in JavaScript.
- **Switch layouts.** Keep one dock for work and one for home, and change with a shortcut, a swipe,
  or a Focus mode.
- **Feel at home.** Magnification, folders, the Trash, and minimized windows work the way you're
  used to.
- **Free and open source.** MIT licensed, with no account to create.

## Install

OpenDock is in beta. It needs macOS 15 or later and runs on Apple silicon and Intel.

1. Download `OpenDock-<version>.zip` from the newest version on the
   [Releases page](https://github.com/newyorkcompute/opendock/releases), unzip it, and move
   `OpenDock.app` to your Applications folder. You can also
   [build it from source](#build-and-run).
2. Open it. It isn't notarized by Apple yet, so macOS blocks it the first time:
   1. In the warning, click **Done**, not the blue **Move to Trash**.
   2. Go to **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**.
   3. Click **Open Anyway** in the second warning, then use Touch ID or an administrator's
      password.
3. Look for the dock icon in the menu bar. Settings, profiles, and Quit are there.

OpenDock looks for a new version about once a day and offers to install it, betas included. To
look right away, choose **Check for Updates…** in the menu bar menu. In `0.1.0-beta.1` that shows
an error until the next version is out.

To check first that the zip was built by this repo's CI, run
`gh attestation verify OpenDock-*.zip --repo newyorkcompute/opendock`
(see [Releasing](RELEASING.md#verifying-a-download)).

## Features

<table>
  <tr>
    <td width="50%"><img src="docs/assets/dock-hover-mail.png" alt="The pointer over Mail: Mail and its neighbors are magnified, and a Mail label floats above it."></td>
    <td width="50%"><img src="docs/assets/dock-hover-widget.png" alt="The pointer over the Weather widget: its tile is a little larger, with a Weather label above. Music and the Clock widget beside it are magnified too."></td>
  </tr>
  <tr>
    <td>Icons near the pointer grow with a smooth falloff and push their neighbors aside.</td>
    <td>Widgets grow too, a little less, and their text stays sharp.</td>
  </tr>
</table>

<details>
<summary><b>All features</b></summary>

- Floating dock at the bottom, left, or right of the screen, on the display you choose
- Liquid Glass on macOS 26 and later, with Frosted or Solid materials as alternatives
- Apps, folders and files, small or regular spacers, and dividers. Click a divider for
  quick settings (hiding, magnification, position), like the Dock's separators
- Click and hold a folder (or choose Browse from its menu) to see what's in it: open items,
  step into subfolders, drag files out, and sort by name, date, or kind. A folder hops
  once when a new file lands in it, like Downloads in Apple's Dock
- The Trash at the end of the dock, like the Dock's: its icon shows whether it's empty, a
  click opens it in Finder, the menu empties it, and dropping files on it trashes them
  (dropping a dock item removes it from the dock). Settings > Dock Items can hide it
- Running-app indicators, and running apps that aren't pinned after the ones that are, like
  the Dock's (Settings > General can hide them). Optionally, the apps you used last come after
  those, like the Dock's recent apps
- Magnification like the Dock's: icons near the pointer grow with a smooth falloff and
  push their neighbors aside, with an adjustable size and a name label above the hovered item.
  Widget tiles grow along with them, a little less, and stay sharp
- Fits itself to the screen: when the dock gets too long, its icons shrink, and grow back
  when there's room
- Auto-hide with a configurable delay. In full-screen apps, hold the pointer at the dock's
  edge for a moment to show the dock, like Apple's Dock
- Optionally hides Apple's Dock while it runs, and puts your Dock settings back when it quits
- Drag items in the dock to reorder them, and drop apps or folders from Finder to add them.
  Drag an item well away from the dock and hold it there a moment to remove it, with a
  puff of smoke, like the Dock. Running and recent apps can be dragged in among the pinned
  items to keep them there; a recent app dragged away is forgotten, and a running one
  springs back
- Right-click an app to see its windows and bring one to the front, and optionally click
  the active app's icon to minimize its windows (see [Window management](#window-management))
- Minimized windows sit at the end of the dock, before the Trash, each with its title.
  Clicking one restores it. A thumbnail appears when Screen Recording is already allowed;
  otherwise the item is the app's icon with a small window glyph
- Profiles: keep several layouts (say, Work and Home) and switch between them from the menu
  bar, with your own global shortcuts, or by swiping sideways on the dock (⌘-scroll works
  with a mouse). A Focus mode can switch profiles too (see [Focus modes](#focus-modes))
- Keyboard control: a global shortcut shows the dock and selects an item; arrow keys move
  along it, Return opens, Space browses a folder or opens a widget, Delete removes, Escape
  puts the keyboard back. The selection is announced to VoiceOver
- Widgets: Clock, Battery, Calendar, System Activity, Weather, Now Playing, Time Progress, Network,
  Reminders, Focus Timer, Countdown, Stopwatch, Alarm, Sticky Note, Stocks, Shortcuts, and AirDrop, plus
  [scripted ones](docs/scripted-widgets.md) you write in JavaScript
- Checks for updates by itself, or from the menu bar
- Settings window with General, Profiles, Dock Items, Widgets, and About tabs
- Export and import your layout as JSON
- Launch at login
- Menu bar menu for showing and hiding the dock, adding items, and backups
- Starts with the apps, folders, and spacers already in your Apple Dock, which it only reads
- A short welcome window on first launch, which can switch those for a few common apps

</details>

## Widgets

<p align="center">
  <img src="docs/assets/dock-widgets-live.png" width="820" alt="Four widget tiles in the dock: Weather with 41° and clouds in New York, Stocks with Apple's price and a chart of the day, Network with download and upload speeds, and System Activity with 8% CPU and rings for memory and disk.">
  <img src="docs/assets/dock-widgets-time.png" width="820" alt="Five widget tiles in the dock: Focus Timer at 25:00, Countdown with 4 days and 2 hours to New Year, Time Progress with bars for the year, month and day, a yellow Sticky Note that says Ship it! Then take a nap, and AirDrop.">
</p>

Widgets are small live tiles that sit in the dock next to your apps. Click one to open a
popover with more detail. Each widget has its own options in Settings > Dock Items.

<p align="center">
  <img src="docs/assets/widget-popover.png" width="381" alt="The Weather widget's popover for New York: 41° and overcast, feels like 35°, the next hours, and a 4-day forecast with rain and snow showers.">
</p>

Built in: Clock, Calendar, Weather, Reminders, Now Playing, Stocks, Battery, System Activity,
Network, Focus Timer, Countdown, Stopwatch, Alarm, Time Progress, Sticky Note, Shortcuts, and
AirDrop.

<details>
<summary><b>All widgets and their options</b></summary>

| Widget | In the dock | Click for | Options |
| --- | --- | --- | --- |
| Calendar | Today's date and your next event | Today's events, with a Join button for meetings that have a link | Show next event |
| Clock | The time, with the date or your own label below | The full date, time zone, and a calendar you can page through by month | Seconds, date, 12 or 24 hours, time zone, label |
| Battery | Charge level and power source | Each battery, including connected accessories, and a shortcut to Battery Settings | Percentage, accessory batteries |
| System Activity | CPU with a one-minute sparkline, plus memory and disk rings | Per-core CPU and load average, the memory breakdown and swap, the startup disk, and a shortcut to Activity Monitor | Which of CPU, memory, and disk to show; CPU history |
| Weather | Current conditions and temperature for your location or a city | Feels-like, humidity and wind, the next 12 hours, and a 4-day forecast | °C or °F, caption, location |
| Now Playing | Artwork, title and artist of whatever is playing in any app, with previous, play/pause and next buttons; hidden while nothing plays | The album, a position bar, bigger controls, and an Open button for the player | Buttons, stay visible when idle |
| Time Progress | How much of the year, month, week, and day has passed, as bars or rings with a percentage | All four periods with a precise percentage, the day of the period, and what's left | Which periods to show; bars or rings |
| Network | Download and upload speeds with a one-minute sparkline | A bigger chart, each connected interface with its speeds and addresses, and a shortcut to Network Settings | Which speeds to show, history, bytes or bits, interface |
| Reminders | How many reminders are waiting, and the list's name | Your reminders grouped into overdue, today, upcoming, and no date, each with a circle to complete it, and a shortcut to Reminders | Which list, all or only due today, list name |
| Focus Timer | A pomodoro ring with the time left in the session or break, and a play/pause button | A bigger ring with Start, Pause, Skip and Reset, and the cycle's progress; a notification and chime when a phase ends | Focus, break and long-break lengths, sessions per cycle, auto-start, notifications |
| Countdown | Days and hours (or hours, minutes and seconds) until a date, with your label | The time left in words, and the date to change | Date, label, notification at zero |
| Stopwatch | Elapsed time, the latest lap, and start/stop and lap buttons | The time to a tenth of a second, with laps and their splits, and a button to copy them | Show laps |
| Alarm | The alarm time with its name, or Off; rings with a sound and a notification, with Snooze and Stop on the tile | On/off, time, repeat (once, daily, weekdays, weekends), label and snooze length | Same as the popover, plus sound |
| Sticky Note | The first lines of a note on colored paper; each tile is its own note | A larger editor for the whole note, the paper colors, and a word count | Color (yellow, orange, pink, green, blue, purple, white, black, or translucent), the note |
| Stocks | A symbol's price and the day's change with its price line, each symbol in turn, or a short list of changes | The whole watchlist, a chart with 1D, 5D, 1M, 6M and 1Y tabs, the market's state, and a shortcut to the Stocks app | Symbols (with search), style, percent or amount, chart, refresh interval |
| Shortcuts | A shortcut's icon and name; click to run it without the Shortcuts app coming to the front | The shortcut's last result, the ones run lately, and every shortcut on the Mac, each a click away, with a menu to put one in the tile or edit it in Shortcuts | Which shortcut, icon, color, show name |
| AirDrop | The AirDrop icon; drop files, folders, or links on it to send them, and the AirDrop sheet lists the devices nearby | The AirDrop window in Finder | Show the name |
| Scripted Widget | Whatever a small JavaScript file in your Widgets folder describes: text, numbers, rings, bars, icons, and sparklines, redrawn on the schedule the script asks for, and able to fetch declared hosts and remember state | Nothing yet | Which widget to run, plus the settings its manifest declares |

</details>

<details>
<summary><b>Permissions and where widget data comes from</b></summary>

The Calendar widget asks for calendar access when it first appears (on a fresh install,
once the welcome window is closed), and the Reminders widget asks for reminders access the
same way. Without access they show "Tap to allow", and their popovers have a button to allow
access or open Privacy Settings. The Now Playing widget reads the system's Now Playing (the same data as Control
Center) through a small helper run by `/usr/bin/perl`; if that isn't available it asks
Music and Spotify directly, and macOS asks you once to allow that. The keys each widget stores in
`dock.json` are listed in [docs/widgets.md](docs/widgets.md). To build your own widget,
see [Writing a widget](#writing-a-widget).

The Weather widget uses [Open-Meteo](https://open-meteo.com/) (free, no account) and asks for
location access only when a tile set to Current Location is in the dock; you can pick a city
instead in its settings. It refreshes every 15 minutes while the dock is visible and keeps the
last forecast when offline.

The Stocks widget uses Yahoo Finance's public chart and search endpoints, the same JSON its
website loads: free and without an account, but unofficial, so they may change or
rate-limit without notice, and quotes are delayed by up to 15 minutes on most exchanges.
It fetches only while the dock is visible, never more than once a minute per symbol, and
keeps the last quotes when offline. The client is isolated in `YahooFinanceClient` so another
source can replace it.

The Shortcuts widget lists and runs your shortcuts with the `shortcuts` command-line tool that
comes with macOS, so a shortcut runs in the background without the Shortcuts app coming to the
front (its own dialogs still appear). "Edit in Shortcuts" in the popover opens the editor
through the `shortcuts://` URL scheme. No permission is needed beyond what the shortcut itself
asks for.

The Scripted Widget runs widgets written in JavaScript: a folder with a `manifest.json` and a
`main.js` in `~/Library/Application Support/com.newyorkcompute.opendock/Widgets`. The
script's `render()` returns a description of the tile, and OpenDock draws it with the same
views as the built-in widgets. Each script runs in its own JavaScriptCore context off the main thread, with a time limit on
every call. It can fetch only the hosts its manifest lists, and it can store a small JSON
file beside the package; it still has no general file access. An error shows in the tile and
in the widget's settings, and never takes the dock down. Editing a file in the folder reloads
the widget. Settings can add a folder or a `.zip`, show the permissions it asks for, and
remove it again. `Examples/Widgets/hello` only draws, `open-meteo` fetches a forecast,
`tally` keeps a counter, and `github-stars` shows a repository's stars.
[docs/scripted-widgets.md](docs/scripted-widgets.md) is the format and the API. This is an early preview: scripts can't react to clicks yet.

</details>

## Window management

Right-click a running app in the dock to list its open windows, like Apple's Dock: the
current one is checked, minimized ones have a diamond, and choosing one brings it to the
front. With "Click the active app's icon to minimize its windows" on (Settings > General >
Behavior), clicking the icon of the app you're using minimizes its windows, and clicking it
again restores them. This needs Accessibility access, which OpenDock asks for only when you use
it.

<details>
<summary><b>Permissions and minimized windows</b></summary>

The window list and click-to-minimize need Accessibility access (as do app badges and minimized
windows in the dock), because
macOS only lets apps see and arrange other apps' windows through the Accessibility API.
OpenDock doesn't ask at launch. It asks when you turn on click-to-minimize, badges, or
minimized windows, or choose "Allow Access to Windows…" in an app's menu, and Settings >
General > Accessibility shows whether it's allowed; you can allow it in System Settings >
Privacy & Security > Accessibility at any time. OpenDock only reads window titles and
whether a window is minimized; it doesn't read what's in your windows. Without access, the
dock works as before.

With "Show minimized windows" on (Settings > Dock Items, and on by default), each minimized
window is its own item at the end of the dock, after running and recent apps and before the
Trash. The label is the window's title. Clicking it restores the window and brings the app
forward; right-clicking offers Restore and Close. The list updates as windows are minimized,
restored, or closed, and OpenDock doesn't look for them until Accessibility access is
allowed.

A thumbnail of the window is shown when Screen Recording is already allowed. OpenDock never
asks for Screen Recording on its own; Settings > Dock Items explains it and offers the
prompt. Without that permission, the item is the app's icon with a small window glyph.
Nothing is recorded or saved. Allowing Screen Recording may need a restart of OpenDock.

</details>

## Focus modes

In Settings > Profiles > Focus, pick a profile for each Focus mode (Work, Sleep, Do Not
Disturb, and any you've made). When that Focus turns on, the dock switches to the profile;
"Don't change" leaves the dock alone. When Focus turns off, the dock goes back to the profile
it showed before, or stays, as you choose. If you switch profiles yourself while a Focus is on,
that choice stands. This needs Full Disk Access.

<details>
<summary><b>Why this needs Full Disk Access</b></summary>

macOS doesn't offer apps a way to ask which Focus is on, so OpenDock reads it from the
Focus database in `~/Library/DoNotDisturb/DB`, which macOS protects: reading it needs
Full Disk Access. The Focus section explains this and opens System Settings > Privacy &
Security > Full Disk Access for you; after allowing OpenDock there, quit and reopen it.
OpenDock only reads your Focus settings and never changes them. Without access, profiles
work as before and Focus modes just don't switch them.

</details>

## Build and run

Requirements:

- macOS 15 or later to run OpenDock.
- Xcode 26 or later to build it, for Swift 6.2+ and the macOS 26 SDK. A stock Xcode is
  enough; you don't need a separate Swift toolchain. CI builds every change with the newest
  stable Xcode on GitHub's macOS 26 runner (currently Xcode 26.6 with Swift 6.3.3).

```sh
make run
# or
scripts/build-app.sh --debug
open build/OpenDock.app
```

`make release` builds an optimized bundle in `build/OpenDock.app`. `make test` runs the
unit tests.

Notes:

- If the build fails with a license error, run `sudo xcodebuild -license accept`.
- The app is ad-hoc signed. macOS ties privacy permissions to the signature, so the
  Calendar permission prompt shows up again after each rebuild. Accessibility access stops
  working too, even if System Settings still shows it as allowed: remove OpenDock from the
  list there and allow it again.
- Launch at login only works from the `.app` bundle, not from `swift run`.
- Your layout is stored in `~/Library/Application Support/com.newyorkcompute.opendock/dock.json`.

## Architecture

OpenDock is a single Swift Package. `scripts/build-app.sh` wraps the built binary in a signed
`.app` bundle. For Xcode's debugger, Instruments, or SwiftUI previews, `make xcodeproj`
generates a git-ignored project; see
[Working in Xcode](CONTRIBUTING.md#working-in-xcode) in CONTRIBUTING.

| Target | Role |
| --- | --- |
| `DockCore` | Models (`DockItem`, `DockProfile`, `DockSettings`) and JSON persistence (`DockStore`). No UI, fully unit-tested. |
| `DockWidgetKit` | The widget contract (`DockWidget`), the `WidgetRegistry`, shared tile views, and environment values. |
| `SystemServices` | Thin wrappers over macOS APIs: running apps, power sources, EventKit, icons, launching, hiding Apple's Dock. |
| `Widgets/*` | One target per built-in widget (see [Widgets](#widgets) for the list), plus `BuiltInWidgets`, which registers them. |
| `ScriptedWidgetRuntime` | The scripted-widget package format (manifest, tile description, limits) and the JavaScriptCore engine that runs one script on its own actor. No UI, unit-tested. |
| `DockShell` | The dock panel: window, positioning, auto-hide, item views, drag and drop. |
| `OpenDock` (`App/`) | The menu bar app: wires everything together, plus the menu, Settings window, and launch at login. |

UI targets compile with main-actor default isolation under Swift 6 strict concurrency.

## Writing a widget

For a widget that shows some text, a number, a ring, or a chart, you don't need to build
OpenDock: write it in JavaScript and drop it in your Widgets folder, as
[docs/scripted-widgets.md](docs/scripted-widgets.md) explains. The rest of this section is
about built-in widgets, written in Swift.

A widget is a type that conforms to `DockWidget`. The dock stores `WidgetInstance` values
(a type ID plus a `[String: String]` settings bag) and asks the registry to render them.

```swift
import DockCore
import DockWidgetKit
import SwiftUI

public enum HelloWidget: DockWidget {
    public static let typeID = "com.example.widget.hello"   // stable, never change it
    public static let displayName = "Hello"
    public static let systemImage = "hand.wave"
    public static let summary = "Says hello."

    // Every key the widget reads: name, value type, default, and a one-line description.
    // The settings UI, load-time validation, and docs/widgets.md all come from this.
    public static let settingsSchema = WidgetSettingsSchema([name])
    static let name = WidgetSettingKey("name", type: .text, default: "World", summary: "Who to greet.")

    public static func makeView(instance: WidgetInstance) -> AnyView {
        AnyView(HelloTile(instance: instance))
    }

    // Optional: makePopout(instance:) for a click-to-open popover,
    // makeSettingsView(instance:) for options in Settings > Dock Items, and
    // acceptsDrop(_:instance:) with performDrop(_:instance:) to take drops on the tile.
}

struct HelloTile: View {
    let instance: WidgetInstance

    var body: some View {
        WidgetTile {
            // Reading through the key gives the default when the value is missing or invalid.
            WidgetPrimaryText("Hello, \(HelloWidget.name.value(in: instance.settings))")
        }
    }
}
```

<details>
<summary><b>Guidelines for built-in widgets</b></summary>

- Wrap the content in `WidgetTile` and use `WidgetPrimaryText` and `WidgetSecondaryText`
  so the tile scales with the icon-size setting (`\.dockIconSize`). Size anything else
  from `\.dockIconSize` too: it includes the tile's magnification, so the tile is laid
  out again, with sharp text, as it grows under the pointer. For a circular gauge, use
  `WidgetRing` rather than drawing your own.
- Poll in `.whileDockIsVisible { … }`, which stops while nobody can see the dock: it's hidden, behind a
  full-screen app, or on a sleeping display. For a tile that redraws on a schedule, wrap it in
  `WidgetTicking(interval:) { now in … }`, which already slows to an hourly catch-up then.
- If the widget needs a permission, ask for it on its own only while
  `\.widgetsMayRequestAccess` is true. It's false while the welcome window is open on a
  fresh install.
- Tiles come and go with the view hierarchy, so don't start or stop anything that has to
  outlive them (an alarm, a scheduled notification) in `onAppear` and `onDisappear`.
  Implement `placementsChanged(_:)` instead: it's called with every instance of the widget in
  the active profile whenever the layout changes, whether or not their tiles are on screen.
- Save settings through `\.widgetUpdateSettings`, never through your own files. In a
  settings view, `updater.boolBinding(key, in: instance)`, `stringBinding`, `intBinding`
  and `choiceBinding` give you bindings that read through the schema and persist each
  change; `WidgetTextSetting` is a text field that saves on submit rather than on every
  keystroke, and `WidgetCaption` is the footnote under a control.

</details>

Then add a target under `Sources/Widgets/` in `Package.swift`, add it as a dependency of
`BuiltInWidgets`, and append it to `BuiltInWidgets.all`. That registers it at launch,
validates its saved settings against the schema, and adds it to the widget docs; run
`make widget-docs` to regenerate [docs/widgets.md](docs/widgets.md).

## Roadmap

What's planned next. Bugs and ideas are tracked as
[GitHub issues](https://github.com/newyorkcompute/opendock/issues).

- Notarized releases, so the first open needs no extra step
- Clickable [scripted widgets](docs/scripted-widgets.md): scripts can draw, fetch, and store, but not react to clicks yet
- Homebrew cask

## Contributing

Issues and pull requests are welcome. Please keep changes focused, match the existing
style, and run `swift build` and `swift test` before opening a PR. New widgets are a
great place to start. See [CONTRIBUTING.md](CONTRIBUTING.md) for the conventions and how
to test, and the [Code of Conduct](CODE_OF_CONDUCT.md). Report security issues as described
in [SECURITY.md](SECURITY.md).

## License

MIT. See [LICENSE](LICENSE). Updates use [Sparkle](https://sparkle-project.org), whose license is in
[ThirdPartyLicenses.txt](App/Resources/ThirdPartyLicenses.txt). OpenDock is inspired by [Dockset](https://dockset.app).

import AppKit

// The parts of scripts/screenshots.py that need macOS APIs. Coordinates are in points from
// the top left of the main display, as `screencapture` wants them.
//
//   screenshot-helper display    print the area apps can use: "<x> <y> <width> <height> <scale>"
//   screenshot-helper move x y   move the pointer
//   screenshot-helper click x y  click there
//   screenshot-helper backdrop   cover the main display with a plain gradient until killed

let arguments = Array(CommandLine.arguments.dropFirst())

guard let screen = NSScreen.screens.first else {
    fputs("no display\n", stderr)
    exit(1)
}

switch arguments.first {
case "display":
    let area = screen.visibleFrame
    print(
        Int(area.minX), Int(screen.frame.maxY - area.maxY), Int(area.width), Int(area.height),
        Int(screen.backingScaleFactor))
case "move":
    guard arguments.count == 3, let x = Double(arguments[1]), let y = Double(arguments[2]) else {
        fputs("expected: move x y\n", stderr)
        exit(2)
    }
    CGEvent(
        mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: x, y: y),
        mouseButton: .left)?
        .post(tap: .cghidEventTap)
    // Give the window server time to take the event before this process goes away.
    usleep(20_000)
case "click":
    guard arguments.count == 3, let x = Double(arguments[1]), let y = Double(arguments[2]) else {
        fputs("expected: click x y\n", stderr)
        exit(2)
    }
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        CGEvent(
            mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: y),
            mouseButton: .left)?
            .post(tap: .cghidEventTap)
        usleep(60_000)
    }
case "backdrop":
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let window = NSWindow(
        contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
    // Above ordinary windows, below the dock.
    window.level = .floating
    let gradient = CAGradientLayer()
    gradient.colors = [
        NSColor(srgbRed: 0.16, green: 0.20, blue: 0.45, alpha: 1).cgColor,
        NSColor(srgbRed: 0.45, green: 0.25, blue: 0.52, alpha: 1).cgColor,
        NSColor(srgbRed: 0.86, green: 0.46, blue: 0.42, alpha: 1).cgColor,
    ]
    gradient.startPoint = CGPoint(x: 0, y: 1)
    gradient.endPoint = CGPoint(x: 1, y: 0)
    let view = NSView(frame: screen.frame)
    view.layer = gradient
    view.wantsLayer = true
    window.contentView = view
    window.orderFrontRegardless()
    app.run()
default:
    fputs("expected display, move, click, or backdrop\n", stderr)
    exit(2)
}

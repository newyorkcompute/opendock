import CoreGraphics
import Foundation

// The parts of scripts/screenshots.py that need macOS APIs.
//
//   screenshot-helper retina       switch the main display to a 2x mode for this login session
//                                  (if it has one), and print its size: "<width> <height> <scale>"
//   screenshot-helper move x y     move the pointer there, in points from the top left
//   screenshot-helper click x y    move there and click

let arguments = Array(CommandLine.arguments.dropFirst())
let display = CGMainDisplayID()

func post(_ type: CGEventType, at point: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
        .post(tap: .cghidEventTap)
}

func point() -> CGPoint {
    guard arguments.count == 3, let x = Double(arguments[1]), let y = Double(arguments[2]) else {
        fputs("expected: \(arguments.first ?? "") x y\n", stderr)
        exit(2)
    }
    return CGPoint(x: x, y: y)
}

switch arguments.first {
case "retina":
    let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
    let modes = CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
    // The smallest 2x mode that still fits a full dock, so the dock fills the picture.
    let retina = modes
        .filter { $0.pixelWidth == $0.width * 2 && $0.width >= 1280 && $0.isUsableForDesktopGUI() }
        .min { $0.width < $1.width }
    if let retina {
        var configuration: CGDisplayConfigRef?
        if CGBeginDisplayConfiguration(&configuration) == .success {
            CGConfigureDisplayWithDisplayMode(configuration, display, retina, nil)
            CGCompleteDisplayConfiguration(configuration, .forSession)
        }
    }
    let bounds = CGDisplayBounds(display)
    let mode = CGDisplayCopyDisplayMode(display)
    let scale = mode.map { $0.pixelWidth / max($0.width, 1) } ?? 1
    print(Int(bounds.width), Int(bounds.height), scale)
case "move":
    post(.mouseMoved, at: point())
case "click":
    let target = point()
    post(.mouseMoved, at: target)
    usleep(300_000)
    post(.leftMouseDown, at: target)
    usleep(50_000)
    post(.leftMouseUp, at: target)
default:
    fputs("expected retina, move, or click\n", stderr)
    exit(2)
}
// Give the window server time to take the event before this process goes away.
usleep(20_000)

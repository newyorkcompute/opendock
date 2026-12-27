import AppKit
import ScriptedWidgetRuntime
import SwiftUI
import Testing

@testable import ScriptedWidgets

/// The sheet that asks before a scripted widget is added.
@MainActor
@Suite("Install confirmation")
struct InstallConfirmationTests {
    /// The sheet at its own size, for a widget that may contact `hosts`. It's in a window that is
    /// never shown, because a scroll view doesn't lay out its content without one.
    private func sheet(hosts: [String]) throws -> NSWindow {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InstallConfirmationTests-\(UUID().uuidString)", isDirectory: true)
        let package = root.appendingPathComponent("test", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest: [String: Any] = [
            "apiVersion": 1, "id": "com.example.test", "name": "Test", "version": "1.0", "summary": "A test.",
            "permissions": ["network": hosts],
        ]
        try JSONSerialization.data(withJSONObject: manifest)
            .write(to: package.appendingPathComponent("manifest.json"))
        try Data("function render() { return { elements: [] }; }".utf8)
            .write(to: package.appendingPathComponent("main.js"))
        let library = ScriptedWidgetLibrary(directory: root.appendingPathComponent("Widgets", isDirectory: true))
        let inspection = try #require(library.inspect(url: package))
        let view = NSHostingView(rootView: InstallConfirmation(inspection: inspection, cancel: {}, confirm: {}))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: .borderless, backing: .buffered,
            defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.layoutIfNeeded()
        return window
    }

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
    }

    @Test func permissionsThatDoNotFitScrollInsteadOfBeingCutOff() throws {
        let label = String(repeating: "a", count: 60)
        let window = try sheet(hosts: (1 ... 32).map { "n\($0).\(label).\(label).example.com" })
        let view = try #require(window.contentView)
        // The Settings window is 640 points tall.
        #expect(view.frame.height < 600)
        let scrollView = try #require(scrollViews(in: view).first)
        let text = try #require(scrollView.documentView)
        // Each host takes two lines, at 13 points a line.
        #expect(text.frame.height > 32 * 2 * 13)
        #expect(text.frame.height > scrollView.contentView.bounds.height)
    }

    @Test func permissionsThatFitDoNotScroll() throws {
        let window = try sheet(hosts: ["api.example.com"])
        let view = try #require(window.contentView)
        #expect(scrollViews(in: view).isEmpty)
        #expect(view.frame.height < 300)
    }
}

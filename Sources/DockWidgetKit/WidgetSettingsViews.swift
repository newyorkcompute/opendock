import DockCore
import SwiftUI

// Pieces for a widget's settings view and popover that every widget would otherwise
// write for itself.

/// A text field for a `.text` key. The value is saved on submit and when the view goes
/// away, not on every keystroke, so typing doesn't rewrite `dock.json` over and over.
///
/// ```swift
/// WidgetTextSetting("Label", key: ClockSettings.label, instance: instance)
/// ```
public struct WidgetTextSetting: View {
    private let title: LocalizedStringKey
    private let key: WidgetSettingKey
    private let instance: WidgetInstance
    private let prompt: Text?

    @Environment(\.widgetUpdateSettings) private var updater
    /// What's typed but not saved yet. Nil shows the stored value.
    @State private var draft: String?

    /// - Parameters:
    ///   - title: The field's label.
    ///   - key: The `.text` key to edit.
    ///   - instance: The widget the setting belongs to.
    ///   - prompt: Placeholder shown while the field is empty.
    public init(
        _ title: LocalizedStringKey, key: WidgetSettingKey, instance: WidgetInstance, prompt: Text? = nil
    ) {
        self.title = title
        self.key = key
        self.instance = instance
        self.prompt = prompt
    }

    public var body: some View {
        TextField(title, text: Binding(get: { draft ?? stored }, set: { draft = $0 }), prompt: prompt)
            .onSubmit(commit)
            // effect: closing the settings doesn't submit the field, and what was typed should still be
            // saved.
            .onDisappear(perform: commit)
    }

    private var stored: String { key.value(in: instance.settings) }

    private func commit() {
        guard let draft else { return }
        self.draft = nil
        if draft != stored { updater.set(key.name, to: draft) }
    }
}

/// Secondary explanatory text: a footnote under a settings control, or a detail line in
/// a popover.
public struct WidgetCaption: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

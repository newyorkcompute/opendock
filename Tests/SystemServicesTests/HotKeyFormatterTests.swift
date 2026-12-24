import Carbon.HIToolbox
import DockCore
import Testing

@testable import SystemServices

@MainActor
@Suite("Spoken shortcut names")
struct HotKeyFormatterTests {
    @Test func modifiersAreWordsInMenuOrder() {
        let hotKey = HotKey(
            keyCode: UInt16(kVK_RightArrow), modifiers: [.control, .option, .shift, .command])
        #expect(
            HotKeyFormatter.spokenString(for: hotKey) == "Control Option Shift Command Right Arrow")
    }

    @Test func arrowsAndEditingKeysAreWords() {
        #expect(HotKeyFormatter.spokenKeyName(UInt16(kVK_LeftArrow)) == "Left Arrow")
        #expect(HotKeyFormatter.spokenKeyName(UInt16(kVK_UpArrow)) == "Up Arrow")
        #expect(HotKeyFormatter.spokenKeyName(UInt16(kVK_Delete)) == "Delete")
        #expect(HotKeyFormatter.spokenKeyName(UInt16(kVK_Escape)) == "Escape")
        #expect(HotKeyFormatter.spokenKeyName(UInt16(kVK_Return)) == "Return")
    }

    @Test func aShortcutWithNoExtraModifiersStillNamesTheKey() {
        let hotKey = HotKey(keyCode: UInt16(kVK_Space), modifiers: [.command])
        #expect(HotKeyFormatter.spokenString(for: hotKey) == "Command Space")
    }
}

@MainActor
@Suite("Shortcuts in menus")
struct HotKeyMenuStringTests {
    @Test func modifiersComeInMenuOrderBeforeTheKey() {
        let hotKey = HotKey(
            keyCode: UInt16(kVK_RightArrow), modifiers: [.command, .shift, .option, .control])
        #expect(HotKeyFormatter.string(for: hotKey) == "⌃⌥⇧⌘→")
    }

    @Test func keysWithoutACharacterHaveASymbolOrName() {
        #expect(HotKeyFormatter.keyName(UInt16(kVK_Space)) == "Space")
        #expect(HotKeyFormatter.keyName(UInt16(kVK_Return)) == "↩")
        #expect(HotKeyFormatter.keyName(UInt16(kVK_F12)) == "F12")
    }

    @Test func aKeyThatDoesNotExistShowsItsNumber() {
        #expect(HotKeyFormatter.keyName(500) == "Key 500")
    }
}

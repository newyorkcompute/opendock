import Foundation
import os

/// The folder in Application Support that holds the layout, scripted widgets, and backups.
///
/// It's named by bundle ID because other apps called OpenDock keep their files in
/// `Application Support/OpenDock`. Early builds of this one did too, so `adoptLegacyFiles`
/// moves what they left there.
public enum SupportDirectory {
    static let name = "com.newyorkcompute.opendock"
    static let legacyName = "OpenDock"

    /// `~/Library/Application Support/com.newyorkcompute.opendock`
    public static func url(fileManager: FileManager = .default) -> URL {
        applicationSupport(fileManager).appendingPathComponent(name, isDirectory: true)
    }

    /// Moves this app's files out of the old folder. Call it at launch, before anything reads
    /// the new one. Files that already exist in the new folder win, and anything this app
    /// didn't write stays where it is, since it may belong to another OpenDock.
    public static func adoptLegacyFiles(fileManager: FileManager = .default) {
        adoptLegacyFiles(in: applicationSupport(fileManager), fileManager: fileManager)
    }

    static func adoptLegacyFiles(in applicationSupport: URL, fileManager: FileManager = .default) {
        let legacy = applicationSupport.appendingPathComponent(legacyName, isDirectory: true)
        let current = applicationSupport.appendingPathComponent(name, isDirectory: true)
        guard let names = try? fileManager.contentsOfDirectory(atPath: legacy.path) else { return }
        let owned = names.filter(isOwned)
        guard !owned.isEmpty else { return }

        do {
            try fileManager.createDirectory(at: current, withIntermediateDirectories: true)
            for name in owned {
                try move(
                    legacy.appendingPathComponent(name), to: current.appendingPathComponent(name),
                    mergingFolders: true, fileManager: fileManager)
            }
            try removeIfEmpty(legacy, fileManager: fileManager)
        } catch {
            Logger(subsystem: "com.newyorkcompute.opendock", category: "SupportDirectory")
                .error("Couldn't move files from \(legacy.path): \(error.localizedDescription)")
        }
    }

    private static func isOwned(_ name: String) -> Bool {
        ["dock.json", "apple-dock-backup.json", "Widgets", "Backups"].contains(name)
            || name.hasPrefix("dock.json.corrupt-")
    }

    /// Moves `source` unless `destination` exists. Two folders are merged one level deep, so
    /// a widget is never a mix of two copies.
    private static func move(
        _ source: URL, to destination: URL, mergingFolders: Bool, fileManager: FileManager
    ) throws {
        guard fileManager.fileExists(atPath: destination.path) else {
            try fileManager.moveItem(at: source, to: destination)
            return
        }
        guard mergingFolders, let children = try? fileManager.contentsOfDirectory(atPath: source.path) else { return }
        for child in children {
            try move(
                source.appendingPathComponent(child), to: destination.appendingPathComponent(child),
                mergingFolders: false, fileManager: fileManager)
        }
        try removeIfEmpty(source, fileManager: fileManager)
    }

    private static func removeIfEmpty(_ directory: URL, fileManager: FileManager) throws {
        guard try fileManager.contentsOfDirectory(atPath: directory.path).isEmpty else { return }
        try fileManager.removeItem(at: directory)
    }

    private static func applicationSupport(_ fileManager: FileManager) -> URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
    }
}

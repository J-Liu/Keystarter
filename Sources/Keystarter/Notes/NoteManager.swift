// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// Manages note data and windows.
final class NoteManager {

    static let shared = NoteManager()

    private let notesDirectory: URL
    private var noteWindows: [UUID: NoteWindow] = [:]
    private var lastWindowFrame: NSRect?

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        notesDirectory = appSupport.appendingPathComponent("Keystarter/notes")

        // Create directory if needed
        try? FileManager.default.createDirectory(at: notesDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Note Data

    /// Get all saved notes.
    func getAllNotes() -> [(id: UUID, title: String, content: String, modifiedAt: Date)] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles) else {
            return []
        }

        var notes: [(UUID, String, String, Date)] = []

        for file in files where file.pathExtension == "txt" {
            let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) ?? UUID()
            let content = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            let firstLine = content.split(separator: "\n").first.map(String.init) ?? "Untitled"
            // Truncate title to ~20 characters
            let title = firstLine.count > 20 ? String(firstLine.prefix(20)) + "..." : firstLine
            let modifiedAt = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()

            notes.append((id, title, content, modifiedAt))
        }

        // Sort by modification date, newest first
        return notes.sorted { $0.3 > $1.3 }
    }

    /// Save note content.
    func saveNote(id: UUID, content: String) {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).txt")
        try? content.write(to: file, atomically: true, encoding: .utf8)
    }

    /// Delete a note.
    func deleteNote(id: UUID) {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).txt")
        try? FileManager.default.removeItem(at: file)
    }

    /// Get note content.
    func getNoteContent(id: UUID) -> String {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).txt")
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }

    // MARK: - Window Management

    /// Create a new note window.
    @discardableResult
    func createNewNote() -> NoteWindow {
        let id = UUID()
        let window = NoteWindow(noteId: id)

        // Offset from last window position
        if let lastFrame = lastWindowFrame {
            let offset: CGFloat = 30
            let newFrame = NSRect(x: lastFrame.origin.x + offset,
                                  y: lastFrame.origin.y - offset,
                                  width: lastFrame.width,
                                  height: lastFrame.height)
            window.setFrame(newFrame, display: false)
        }

        lastWindowFrame = window.frame
        noteWindows[id] = window
        window.show()

        // Refresh menus
        DispatchQueue.main.async {
            (NSApp.delegate as? AppDelegate)?.refreshNotesMenus()
        }

        return window
    }

    /// Open an existing note.
    func openNote(id: UUID) {
        // If window already exists, bring it to front
        if let existing = noteWindows[id] {
            existing.show()
            return
        }

        // Create new window for existing note
        let window = NoteWindow(noteId: id)
        noteWindows[id] = window
        window.show()
    }

    /// Close and optionally delete a note.
    func closeNote(id: UUID, delete: Bool = false) {
        if delete {
            // Delete the file
            deleteNote(id: id)
        }

        // Remove window and close it
        if let window = noteWindows.removeValue(forKey: id) {
            window.close()
        }
    }

    /// Get all open note windows.
    func getOpenNoteWindows() -> [NoteWindow] {
        return Array(noteWindows.values)
    }

    /// Get all open note IDs.
    func getOpenNoteIds() -> [UUID] {
        return Array(noteWindows.keys)
    }

    /// Show all notes.
    func showAllNotes() {
        let notes = getAllNotes()
        if notes.isEmpty {
            createNewNote()
        } else {
            for note in notes {
                openNote(id: note.id)
            }
        }
    }

    /// Window was closed from within NoteWindow.
    func windowDidClose(id: UUID) {
        noteWindows.removeValue(forKey: id)
    }

    /// Update appearance of all open note windows.
    func updateAllWindowsAppearance() {
        for window in noteWindows.values {
            window.updateAppearance()
        }
    }
}
// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import KeystarterCore

/// Plugin for note commands in launcher.
final class NotePlugin: Plugin {

    var keyword: String { "note" }

    var pluginDescription: String { "Manage floating notes" }

    func query(_ input: String) -> [PluginResult] {
        let lower = input.lowercased().trimmingCharacters(in: .whitespaces)

        // Empty or "new" - create new note
        if lower.isEmpty || lower == "new" {
            return [createNewResult()]
        }

        // "list" - show all notes
        if lower == "list" || lower == "ls" {
            return createListResults()
        }

        // Default: show list
        return createListResults()
    }

    private func createNewResult() -> PluginResult {
        PluginResult(
            title: "New Note",
            subtitle: "Create a new floating note",
            icon: NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: nil),
            action: { NoteClient.shared.createNewNote() }
        )
    }

    private func createListResults() -> [PluginResult] {
        var results: [PluginResult] = []

        // First: create new note option
        results.append(createNewResult())

        // Then: list existing notes
        let notes = NoteClient.shared.getAllNotes()
        for note in notes {
            let result = PluginResult(
                title: note.title,
                subtitle: note.content.prefix(50).replacingOccurrences(of: "\n", with: " "),
                icon: NSImage(systemSymbolName: "note.text", accessibilityDescription: nil),
                action: { NoteClient.shared.openNote(id: note.id) }
            )
            results.append(result)
        }

        return results
    }
}
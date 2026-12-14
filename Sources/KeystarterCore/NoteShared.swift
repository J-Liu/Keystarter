// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import Foundation

/// Message port name for IPC between main app and helper
public enum NoteIPC {
    public static let portName = "com.keystarter.note.helper"
    
    /// Message types
    public enum MessageType: Int {
        case createNote = 1
        case openNote = 2
        case closeNote = 3
        case closeAllNotes = 4
        case updateAppearance = 5
        case terminate = 6
        case noteCreated = 100
        case noteDeleted = 101
    }
    
    /// Create message data for a command
    public static func createMessage(type: MessageType, noteId: UUID? = nil) -> Data {
        var data = Data()
        var typeValue = Int32(type.rawValue).littleEndian
        data.append(contentsOf: withUnsafeBytes(of: &typeValue) { Array($0) })
        if let noteId = noteId {
            data.append(noteId.uuidString.data(using: .utf8)!)
        }
        return data
    }
    
    /// Parse message data
    public static func parseMessage(_ data: Data) -> (type: MessageType, noteId: UUID?) {
        guard data.count >= 4 else { return (.createNote, nil) }
        
        let typeRaw = data.prefix(4).withUnsafeBytes { $0.load(as: Int32.self).littleEndian }
        let type = MessageType(rawValue: Int(typeRaw)) ?? .createNote
        
        if data.count > 4 {
            let idString = String(data: data.dropFirst(4), encoding: .utf8) ?? ""
            let noteId = UUID(uuidString: idString)
            return (type, noteId)
        }
        
        return (type, nil)
    }
}

/// Notification names for IPC between main app and helper (for events from helper)
public enum NoteNotification {
    public static let noteCreated = Notification.Name("com.keystarter.note.created")
    public static let noteDeleted = Notification.Name("com.keystarter.note.deleted")
    
    /// Keys for notification userInfo
    public enum Key {
        public static let noteId = "noteId"
    }
}

/// Shared note data manager - both processes can access the same files
public final class NoteDataManager {
    public static let shared = NoteDataManager()
    
    public let notesDirectory: URL
    
    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        notesDirectory = appSupport.appendingPathComponent("Keystarter/notes")
        
        // Create directory if needed
        try? FileManager.default.createDirectory(at: notesDirectory, withIntermediateDirectories: true)
    }
    
    /// Get all saved notes
    public func getAllNotes() -> [(id: UUID, title: String, content: String, modifiedAt: Date)] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles) else {
            return []
        }
        
        var notes: [(UUID, String, String, Date)] = []
        
        for file in files where file.pathExtension == "txt" {
            let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) ?? UUID()
            let content = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            let firstLine = content.split(separator: "\n").first.map(String.init) ?? "Untitled"
            let title = firstLine.count > 20 ? String(firstLine.prefix(20)) + "..." : firstLine
            let modifiedAt = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            
            notes.append((id, title, content, modifiedAt))
        }
        
        return notes.sorted { $0.3 > $1.3 }
    }
    
    /// Save note content
    public func saveNote(id: UUID, content: String) {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).txt")
        try? content.write(to: file, atomically: true, encoding: .utf8)
    }
    
    /// Delete a note
    public func deleteNote(id: UUID) {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).txt")
        try? FileManager.default.removeItem(at: file)
    }
    
    /// Get note content
    public func getNoteContent(id: UUID) -> String {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).txt")
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }
    
    /// Check if note exists
    public func noteExists(id: UUID) -> Bool {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).txt")
        return FileManager.default.fileExists(atPath: file.path)
    }
}
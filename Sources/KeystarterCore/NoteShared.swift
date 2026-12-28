// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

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
    public static func createMessage(type: MessageType, noteId: UUID? = nil, theme: String? = nil) -> Data {
        var data = Data()
        var typeValue = Int32(type.rawValue).littleEndian
        data.append(contentsOf: withUnsafeBytes(of: &typeValue) { Array($0) })
        if let noteId = noteId {
            data.append(noteId.uuidString.data(using: .utf8)!)
        } else if let theme = theme {
            // For updateAppearance, include theme setting
            data.append(theme.data(using: .utf8)!)
        }
        return data
    }

    /// Parse message data
    public static func parseMessage(_ data: Data) -> (type: MessageType, noteId: UUID?, theme: String?) {
        guard data.count >= 4 else { return (.createNote, nil, nil) }

        let typeRaw = data.prefix(4).withUnsafeBytes { $0.load(as: Int32.self).littleEndian }
        let type = MessageType(rawValue: Int(typeRaw)) ?? .createNote

        if data.count > 4 {
            let extraData = data.dropFirst(4)
            if type == .updateAppearance {
                let theme = String(data: extraData, encoding: .utf8) ?? "system"
                return (type, nil, theme)
            } else {
                let idString = String(data: extraData, encoding: .utf8) ?? ""
                let noteId = UUID(uuidString: idString)
                return (type, noteId, nil)
            }
        }

        return (type, nil, nil)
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
    public let imagesDirectory: URL
    
    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        notesDirectory = appSupport.appendingPathComponent("Keystarter/notes")
        imagesDirectory = notesDirectory.appendingPathComponent("images")
        
        // Create directories if needed
        try? FileManager.default.createDirectory(at: notesDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }
    
    // MARK: - Note File Management
    
    /// Get all saved notes (.md files)
    public func getAllNotes() -> [(id: UUID, title: String, content: String, modifiedAt: Date)] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: notesDirectory, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles) else {
            return []
        }
        
        var notes: [(UUID, String, String, Date)] = []
        
        for file in files where file.pathExtension == "md" {
            let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) ?? UUID()
            let content = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            let firstLine = content.split(separator: "\n").first.map(String.init) ?? "Untitled"
            // Remove markdown heading markers for title
            let title = firstLine.replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)
            let displayTitle = title.count > 20 ? String(title.prefix(20)) + "..." : title
            let modifiedAt = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            
            notes.append((id, displayTitle, content, modifiedAt))
        }
        
        return notes.sorted { $0.3 > $1.3 }
    }
    
    /// Save note content (Markdown format)
    public func saveNote(id: UUID, content: String) {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).md")
        try? content.write(to: file, atomically: true, encoding: .utf8)
    }
    
    /// Delete a note and its associated images
    public func deleteNote(id: UUID) {
        // Get content before deleting to find image references
        let content = getNoteContent(id: id)
        
        // Delete the note file
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).md")
        try? FileManager.default.removeItem(at: file)
        
        // Clean up orphaned images
        cleanOrphanedImages(excluding: imagesReferencedIn(content: content))
    }
    
    /// Get note content
    public func getNoteContent(id: UUID) -> String {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).md")
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }
    
    /// Check if note exists
    public func noteExists(id: UUID) -> Bool {
        let file = notesDirectory.appendingPathComponent("\(id.uuidString).md")
        return FileManager.default.fileExists(atPath: file.path)
    }
    
    // MARK: - Image Management
    
    /// Save an image and return its filename
    public func saveImage(_ image: NSImage) -> String? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }
        
        let imageId = UUID().uuidString
        let filename = "\(imageId).png"
        let file = imagesDirectory.appendingPathComponent(filename)
        
        do {
            try pngData.write(to: file)
            return filename
        } catch {
            return nil
        }
    }
    
    /// Get image by filename
    public func getImage(filename: String) -> NSImage? {
        let file = imagesDirectory.appendingPathComponent(filename)
        return NSImage(contentsOf: file)
    }
    
    /// Delete an image file
    public func deleteImage(filename: String) {
        let file = imagesDirectory.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: file)
    }
    
    /// Extract image filenames referenced in markdown content
    public func imagesReferencedIn(content: String) -> Set<String> {
        // Match markdown image syntax: ![alt](images/filename.png)
        let pattern = #"!\[.*?\]\(images/([^)]+)\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        
        let range = NSRange(content.startIndex..., in: content)
        let matches = regex.matches(in: content, range: range)
        
        var images = Set<String>()
        for match in matches {
            if let filenameRange = Range(match.range(at: 1), in: content) {
                images.insert(String(content[filenameRange]))
            }
        }
        return images
    }
    
    /// Clean up images that are not referenced by any note
    public func cleanOrphanedImages(excluding: Set<String> = []) {
        // Get all images referenced by all notes
        var allReferencedImages = excluding
        let notes = getAllNotes()
        
        for note in notes {
            let referenced = imagesReferencedIn(content: note.2)
            allReferencedImages.formUnion(referenced)
        }
        
        // Delete unreferenced images
        guard let files = try? FileManager.default.contentsOfDirectory(at: imagesDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        
        for file in files {
            let filename = file.lastPathComponent
            if !allReferencedImages.contains(filename) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import KeystarterCore

/// Helper application that manages Note windows in a separate process.
/// This prevents Note windows from being brought to front when the main app is activated.
final class HelperDelegate: NSObject {
    
    private var noteWindows: [UUID: NoteWindow] = [:]
    private var lastWindowFrame: NSRect?
    private var messagePort: CFMessagePort?
    
    // MARK: - Logging
    
    private let logPath = NSHomeDirectory() + "/Library/Application Support/Keystarter/notes.log"
    
    private func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] [Helper] \(message)\n"
        let url = URL(fileURLWithPath: logPath)
        
        // Ensure directory exists
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(line.data(using: .utf8)!)
            handle.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
        
        NSLog("[Helper] \(message)")
    }
    
    // MARK: - Setup
    
    func setup() {
        log("Helper starting")
        
        // Set up as an accessory app (no Dock icon)
        NSApplication.shared.setActivationPolicy(.accessory)
        
        // Create message port for IPC
        setupMessagePort()
        
        log("Message port created, ready for messages")
    }
    
    // MARK: - Message Port
    
    private func setupMessagePort() {
        var context = CFMessagePortContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        
        var shouldFreeInfo: DarwinBoolean = false
        
        // Create local message port
        guard let port = CFMessagePortCreateLocal(
            nil,
            NoteIPC.portName as CFString,
            { (port, messageID, data, info) -> Unmanaged<CFData>? in
                guard let info = info, let data = data else { return nil }
                let delegate = Unmanaged<HelperDelegate>.fromOpaque(info).takeUnretainedValue()
                delegate.handleMessage(data: data)
                return nil
            },
            &context,
            &shouldFreeInfo
        ) else {
            log("ERROR: Failed to create message port")
            return
        }
        
        // Add to run loop
        let runLoopSource = CFMessagePortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .defaultMode)
        
        messagePort = port
    }
    
    // MARK: - Message Handling
    
    private func handleMessage(data: CFData) {
        let messageData = data as Data
        let (type, noteId) = NoteIPC.parseMessage(messageData)
        
        log("Received message type: \(type), noteId: \(noteId?.uuidString ?? "nil")")
        
        DispatchQueue.main.async {
            switch type {
            case .createNote:
                self.createNewNote()
            case .openNote:
                if let id = noteId {
                    self.openNote(id: id)
                }
            case .closeNote:
                if let id = noteId {
                    self.closeNote(id: id)
                }
            case .closeAllNotes:
                self.closeAllNotes()
            case .updateAppearance:
                self.updateAppearance()
            case .terminate:
                self.terminate()
            default:
                break
            }
        }
    }
    
    // MARK: - Note Management
    
    private func createNewNote() {
        log("createNewNote")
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
        
        log("Created note window: \(id.uuidString)")
        
        // Notify main app
        DistributedNotificationCenter.default().post(
            name: NoteNotification.noteCreated,
            object: nil,
            userInfo: [NoteNotification.Key.noteId: id.uuidString]
        )
    }
    
    private func openNote(id: UUID) {
        log("openNote: \(id.uuidString)")

        if let existing = noteWindows[id] {
            log("Window exists, bringing to front")
            existing.show()
            return
        }

        log("Creating new window")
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
        log("Window shown")
    }
    
    private func closeNote(id: UUID) {
        log("closeNote: \(id.uuidString)")
        if let window = noteWindows.removeValue(forKey: id) {
            window.close()
        }
    }
    
    private func closeAllNotes() {
        log("closeAllNotes, count: \(noteWindows.count)")
        for window in noteWindows.values {
            window.close()
        }
        noteWindows.removeAll()
    }
    
    private func updateAppearance() {
        log("updateAppearance")
        for window in noteWindows.values {
            window.updateAppearance()
        }
    }
    
    private func terminate() {
        log("terminate")
        NSApplication.shared.terminate(nil)
    }
    
    // MARK: - Window Close Handler
    
    func handleWindowClosed(noteId: UUID) {
        log("handleWindowClosed: \(noteId.uuidString)")
        noteWindows.removeValue(forKey: noteId)
        log("noteWindows count: \(noteWindows.count)")
    }
}

// MARK: - Main

let delegate = HelperDelegate()
delegate.setup()
NSApplication.shared.run()
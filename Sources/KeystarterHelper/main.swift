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
    
    // MARK: - Setup
    
    func setup() {
        // Set up as an accessory app (no Dock icon)
        NSApplication.shared.setActivationPolicy(.accessory)
        
        // Create message port for IPC
        setupMessagePort()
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
            NSLog("[Helper] Failed to create message port")
            return
        }
        
        let runLoopSource = CFMessagePortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .defaultMode)
        
        messagePort = port
    }
    
    // MARK: - Message Handling
    
    private func handleMessage(data: CFData) {
        let messageData = data as Data
        let (type, noteId, theme) = NoteIPC.parseMessage(messageData)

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
                self.updateAppearance(theme: theme)
            case .terminate:
                NSApplication.shared.terminate(nil)
            default:
                break
            }
        }
    }
    
    // MARK: - Note Management
    
    private func createNewNote() {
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
        
        // Notify main app
        DistributedNotificationCenter.default().post(
            name: NoteNotification.noteCreated,
            object: nil,
            userInfo: [NoteNotification.Key.noteId: id.uuidString]
        )
    }
    
    private func openNote(id: UUID) {
        if let existing = noteWindows[id] {
            existing.show()
            return
        }
        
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
    }
    
    private func closeNote(id: UUID) {
        if let window = noteWindows.removeValue(forKey: id) {
            window.close()
        }
    }
    
    private func closeAllNotes() {
        for window in noteWindows.values {
            window.close()
        }
        noteWindows.removeAll()
    }
    
    private func updateAppearance(theme: String?) {
        for window in noteWindows.values {
            window.updateAppearance(theme: theme)
        }
    }
}

// MARK: - Main

let delegate = HelperDelegate()
delegate.setup()
NSApplication.shared.run()
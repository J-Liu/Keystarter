// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import KeystarterCore

/// Client for communicating with the Helper process that manages Note windows.
/// Uses CFMessagePort for synchronous IPC with immediate response.
final class NoteClient {
    
    static let shared = NoteClient()
    
    private var helperProcess: Process?
    private var isLaunching = false
    
    private init() {
        setupNotificationListeners()
    }
    
    // MARK: - Helper Process Management
    
    private func ensureHelperRunning() {
        guard helperProcess == nil || !helperProcess!.isRunning else { return }
        guard !isLaunching else { return }
        launchHelper()
    }
    
    private func launchHelper() {
        isLaunching = true
        
        let bundle = Bundle.main
        var helperURL: URL?
        
        // Priority 1: Check in .app bundle
        let appHelperPath = bundle.bundleURL.appendingPathComponent("Contents/MacOS/KeystarterHelper").path
        if FileManager.default.fileExists(atPath: appHelperPath) {
            helperURL = bundle.bundleURL.appendingPathComponent("Contents/MacOS/KeystarterHelper")
        }
        
        // Priority 2: Check in build products directory
        if helperURL == nil, let builtProductsURL = bundle.executableURL?.deletingLastPathComponent() {
            let buildHelperPath = builtProductsURL.appendingPathComponent("KeystarterHelper").path
            if FileManager.default.fileExists(atPath: buildHelperPath) {
                helperURL = builtProductsURL.appendingPathComponent("KeystarterHelper")
            }
        }
        
        guard let helperURL = helperURL else {
            isLaunching = false
            return
        }
        
        let process = Process()
        process.executableURL = helperURL
        process.arguments = []
        
        do {
            try process.run()
            helperProcess = process
            
            // Wait for helper to create message port
            var attempts = 0
            while attempts < 50 {
                if CFMessagePortCreateRemote(nil, NoteIPC.portName as CFString) != nil {
                    break
                }
                Thread.sleep(forTimeInterval: 0.1)
                attempts += 1
            }
        } catch {
            NSLog("[NoteClient] Failed to launch helper: \(error)")
        }
        
        isLaunching = false
    }
    
    // MARK: - Message Port Communication
    
    private func sendToHelper(type: NoteIPC.MessageType, noteId: UUID? = nil) {
        ensureHelperRunning()

        let messageData = NoteIPC.createMessage(type: type, noteId: noteId)

        guard let messagePort = CFMessagePortCreateRemote(nil, NoteIPC.portName as CFString) else {
            NSLog("[NoteClient] Cannot connect to helper message port")
            return
        }

        CFMessagePortSendRequest(
            messagePort,
            0,
            messageData as CFData,
            5.0,
            5.0,
            nil,
            nil
        )
    }

    private func sendToHelper(data: Data) {
        ensureHelperRunning()

        guard let messagePort = CFMessagePortCreateRemote(nil, NoteIPC.portName as CFString) else {
            NSLog("[NoteClient] Cannot connect to helper message port")
            return
        }

        CFMessagePortSendRequest(
            messagePort,
            0,
            data as CFData,
            5.0,
            5.0,
            nil,
            nil
        )
    }
    
    // MARK: - Notification Listeners
    
    private func setupNotificationListeners() {
        let center = DistributedNotificationCenter.default()
        
        center.addObserver(
            self,
            selector: #selector(handleNoteCreated),
            name: NoteNotification.noteCreated,
            object: nil
        )
        
        center.addObserver(
            self,
            selector: #selector(handleNoteDeleted),
            name: NoteNotification.noteDeleted,
            object: nil
        )
    }
    
    @objc private func handleNoteCreated(_ notification: Notification) {
        DispatchQueue.main.async {
            (NSApp.delegate as? AppDelegate)?.refreshNotesMenus()
        }
    }
    
    @objc private func handleNoteDeleted(_ notification: Notification) {
        DispatchQueue.main.async {
            (NSApp.delegate as? AppDelegate)?.refreshNotesMenus()
        }
    }
    
    // MARK: - Public API
    
    func createNewNote() {
        sendToHelper(type: .createNote)
    }
    
    func openNote(id: UUID) {
        sendToHelper(type: .openNote, noteId: id)
    }
    
    func closeNote(id: UUID) {
        sendToHelper(type: .closeNote, noteId: id)
    }
    
    func closeAllNotes() {
        sendToHelper(type: .closeAllNotes)
    }
    
    func updateAppearance() {
        // Include current theme setting in the message
        let theme = UserDefaults.standard.string(forKey: "app.theme") ?? "system"
        let message = NoteIPC.createMessage(type: .updateAppearance, theme: theme)
        sendToHelper(data: message)
    }
    
    func terminateHelper() {
        sendToHelper(type: .terminate)
    }
    
    func getAllNotes() -> [(id: UUID, title: String, content: String, modifiedAt: Date)] {
        return NoteDataManager.shared.getAllNotes()
    }
    
    var isHelperRunning: Bool {
        return helperProcess?.isRunning == true
    }
}
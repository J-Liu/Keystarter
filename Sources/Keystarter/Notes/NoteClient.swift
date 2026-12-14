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
        // Listen for notifications from helper
        setupNotificationListeners()
    }
    
    // MARK: - Logging
    
    private func log(_ message: String) {
        if LogSettings.shared.notesLogEnabled {
            LogSettings.write(message, to: LogSettings.shared.notesLogPath)
        }
        NSLog("[NoteClient] \(message)")
    }
    
    // MARK: - Helper Process Management
    
    /// Ensure the helper process is running
    private func ensureHelperRunning() {
        guard helperProcess == nil || !helperProcess!.isRunning else { return }
        guard !isLaunching else { return }
        
        launchHelper()
    }
    
    /// Launch the helper process
    private func launchHelper() {
        isLaunching = true
        
        // Find the helper executable
        let bundle = Bundle.main
        var helperURL: URL?
        
        log("Looking for helper, bundle.executableURL: \(bundle.executableURL?.path ?? "nil")")
        log("Bundle URL: \(bundle.bundleURL.path)")
        
        // Priority 1: Check in .app bundle's Contents/MacOS/ directory (release build)
        let appHelperPath = bundle.bundleURL.appendingPathComponent("Contents/MacOS/KeystarterHelper").path
        if FileManager.default.fileExists(atPath: appHelperPath) {
            helperURL = bundle.bundleURL.appendingPathComponent("Contents/MacOS/KeystarterHelper")
        }
        
        // Priority 2: Check in build products directory (Xcode build)
        if helperURL == nil, let builtProductsURL = bundle.executableURL?.deletingLastPathComponent() {
            let buildHelperPath = builtProductsURL.appendingPathComponent("KeystarterHelper").path
            if FileManager.default.fileExists(atPath: buildHelperPath) {
                helperURL = builtProductsURL.appendingPathComponent("KeystarterHelper")
            }
        }
        
        guard let helperURL = helperURL else {
            log("ERROR: Helper not found")
            isLaunching = false
            return
        }
        
        log("Launching helper at: \(helperURL.path)")
        
        let process = Process()
        process.executableURL = helperURL
        process.arguments = []
        
        do {
            try process.run()
            helperProcess = process
            log("Helper launched successfully, PID: \(process.processIdentifier)")
            
            // Wait for helper to create message port
            var attempts = 0
            while attempts < 50 {
                if CFMessagePortCreateRemote(nil, NoteIPC.portName as CFString) != nil {
                    log("Helper message port is ready")
                    break
                }
                Thread.sleep(forTimeInterval: 0.1)
                attempts += 1
            }
        } catch {
            log("ERROR: Failed to launch helper: \(error)")
        }
        
        isLaunching = false
    }
    
    // MARK: - Message Port Communication
    
    private func sendToHelper(type: NoteIPC.MessageType, noteId: UUID? = nil) {
        ensureHelperRunning()
        
        let messageData = NoteIPC.createMessage(type: type, noteId: noteId)
        
        let port = CFMessagePortCreateRemote(nil, NoteIPC.portName as CFString)
        guard let messagePort = port else {
            log("ERROR: Cannot connect to helper message port")
            return
        }
        
        var returnData: Unmanaged<CFData>?
        let status = CFMessagePortSendRequest(
            messagePort,
            0,
            messageData as CFData,
            5.0,  // send timeout
            5.0,  // receive timeout
            CFString?.none as CFString?,
            &returnData
        )
        
        if status != 0 {
            log("ERROR: CFMessagePortSendRequest failed with status: \(status)")
        }
    }
    
    // MARK: - Notification Listeners
    
    private func setupNotificationListeners() {
        let center = DistributedNotificationCenter.default()
        
        // Listen for note created/deleted events from helper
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
    
    /// Create a new note
    func createNewNote() {
        log("createNewNote")
        sendToHelper(type: .createNote)
    }
    
    /// Open an existing note
    func openNote(id: UUID) {
        log("openNote: \(id.uuidString)")
        sendToHelper(type: .openNote, noteId: id)
    }
    
    /// Close a specific note
    func closeNote(id: UUID) {
        log("closeNote: \(id.uuidString)")
        sendToHelper(type: .closeNote, noteId: id)
    }
    
    /// Close all notes
    func closeAllNotes() {
        log("closeAllNotes")
        sendToHelper(type: .closeAllNotes)
    }
    
    /// Update appearance of all note windows
    func updateAppearance() {
        log("updateAppearance")
        sendToHelper(type: .updateAppearance)
    }
    
    /// Terminate helper
    func terminateHelper() {
        log("terminateHelper")
        sendToHelper(type: .terminate)
    }
    
    /// Get all saved notes (from shared data)
    func getAllNotes() -> [(id: UUID, title: String, content: String, modifiedAt: Date)] {
        return NoteDataManager.shared.getAllNotes()
    }
    
    /// Check if helper is running
    var isHelperRunning: Bool {
        return helperProcess?.isRunning == true
    }
}
// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// A floating note window.
public final class NoteWindow: NSPanel {

    private let noteId: UUID
    private var textView: NSTextView!
    private var containerView: DraggableView!
    private var scrollView: DraggableScrollView!
    private var saveTimer: Timer?
    private var isDeleted = false

    public static let defaultColor = NSColor(red: 1.0, green: 0.96, blue: 0.6, alpha: 1.0)

    public init(noteId: UUID) {
        self.noteId = noteId

        super.init(contentRect: NSRect(x: 100, y: 100, width: 300, height: 200),
                   styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                   backing: .buffered,
                   defer: false)

        setupWindow()
        setupViews()
        loadContent()
    }

    private func setupWindow() {
        level = .normal
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isMovableByWindowBackground = true

        // Transparent titlebar
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        setContentBorderThickness(0, for: .minY)
        
        backgroundColor = NoteWindow.defaultColor

        if let frameString = UserDefaults.standard.string(forKey: "note.\(noteId.uuidString).frame") {
            let frame = NSRectFromString(frameString)
            if frame != .zero {
                setFrame(frame, display: false)
            }
        }

        minSize = NSSize(width: 150, height: 100)
    }
    
    override public var canBecomeKey: Bool { true }
    override public var canBecomeMain: Bool { true }

    private func setupViews() {
        let color = NoteWindow.getNoteColor()
        let font = NoteWindow.getNoteFont()

        let windowWidth = frame.width
        let windowHeight = frame.height

        // Main container - allows window dragging
        containerView = DraggableView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight))
        containerView.autoresizingMask = [.width, .height]
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = color.cgColor

        // Scroll view - allows window dragging in empty areas
        scrollView = DraggableScrollView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight))
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = color
        scrollView.autoresizingMask = [.width, .height]
        containerView.addSubview(scrollView)

        // Text view
        textView = NSTextView(frame: NSRect(x: 0, y: 0, width: windowWidth - 24, height: windowHeight))
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.usesFontPanel = false
        textView.usesRuler = false
        textView.allowsUndo = true
        textView.delegate = self
        textView.drawsBackground = true
        textView.backgroundColor = color
        textView.font = font
        textView.textColor = .black
        textView.insertionPointColor = .black
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainerInset = NSSize(width: 7, height: 0)

        scrollView.documentView = textView
        contentView = containerView

        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: self)
    }

    public static func getNoteColor() -> NSColor {
        if let colorData = UserDefaults.standard.data(forKey: "note.color"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
            return color
        }
        return defaultColor
    }

    public static func getNoteFont() -> NSFont {
        let fontName = UserDefaults.standard.string(forKey: "note.fontName") ?? ""
        let fontSize = UserDefaults.standard.double(forKey: "note.fontSize")
        let size = fontSize > 0 ? CGFloat(fontSize) : 14.0

        if !fontName.isEmpty, let font = NSFont(name: fontName, size: size) {
            return font
        }
        return .systemFont(ofSize: size)
    }

    /// Update appearance when settings change.
    public func updateAppearance() {
        let color = NoteWindow.getNoteColor()
        let font = NoteWindow.getNoteFont()

        containerView.layer?.backgroundColor = color.cgColor
        scrollView.backgroundColor = color
        textView.backgroundColor = color
        textView.font = font
        backgroundColor = color
    }

    private func loadContent() {
        let content = NoteDataManager.shared.getNoteContent(id: noteId)
        textView.string = content
    }

    public func show() {
        orderFrontRegardless()
        makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        makeFirstResponder(textView)
    }

    @objc private func windowWillClose() {
        guard !isDeleted else { return }

        let content = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        if !content.isEmpty {
            saveContent()
        } else {
            NoteDataManager.shared.deleteNote(id: noteId)
        }

        let frameString = NSStringFromRect(frame)
        UserDefaults.standard.set(frameString, forKey: "note.\(noteId.uuidString).frame")

        // Notify main app via distributed notification
        DistributedNotificationCenter.default().post(
            name: NoteNotification.noteDeleted,
            object: nil,
            userInfo: [NoteNotification.Key.noteId: noteId.uuidString]
        )
        
        // Notify helper to remove from tracking
        NotificationCenter.default.post(
            name: NSNotification.Name("NoteWindowDidClose"),
            object: nil,
            userInfo: ["noteId": noteId]
        )
    }

    private func saveContent() {
        let content = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        if !content.isEmpty {
            NoteDataManager.shared.saveNote(id: noteId, content: textView.string)
        }
    }

    private func scheduleAutoSave() {
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
            self?.saveContent()
        }
    }

    // MARK: - Keyboard Shortcuts

    // Prevent Esc from closing the window - let textView handle it normally
    override public func cancelOperation(_ sender: Any?) {
        // Do nothing - let textView handle Esc normally (e.g., deselect text)
    }

    override public func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }

        let key = event.charactersIgnoringModifiers ?? ""

        // Window management shortcuts - handle here
        switch key {
        case "w":
            close()
            return true
        case "n":
            // Create new note via CFMessagePort
            let messageData = NoteIPC.createMessage(type: .createNote)
            if let port = CFMessagePortCreateRemote(nil, NoteIPC.portName as CFString) {
                CFMessagePortSendRequest(port, 0, messageData as CFData, 1.0, 1.0, nil, nil)
            }
            return true
        case "s":
            saveContent()
            return true
        default:
            break
        }

        // Cmd+Delete for delete note
        if event.keyCode == 51 {
            deleteNote()
            return true
        }

        // Text editing shortcuts - call action methods directly on textView
        guard textView != nil, textView.isEditable else { return false }

        switch key.lowercased() {
        case "a":
            textView.selectAll(nil)
            return true
        case "c":
            textView.copy(nil)
            return true
        case "v":
            textView.paste(nil)
            return true
        case "x":
            textView.cut(nil)
            return true
        case "z":
            if event.modifierFlags.contains(.shift) {
                textView.undoManager?.redo()
            } else {
                textView.undoManager?.undo()
            }
            return true
        default:
            break
        }

        return super.performKeyEquivalent(with: event)
    }

    private func deleteNote() {
        let alert = NSAlert()
        alert.messageText = "Delete this note?"
        alert.informativeText = "This action cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")

        alert.beginSheetModal(for: self) { [weak self] response in
            guard let self = self, response == .alertFirstButtonReturn else { return }

            self.isDeleted = true
            NoteDataManager.shared.deleteNote(id: self.noteId)

            // Notify main app to refresh menus
            DistributedNotificationCenter.default().post(
                name: NoteNotification.noteDeleted,
                object: nil,
                userInfo: [NoteNotification.Key.noteId: self.noteId.uuidString]
            )

            self.close()
        }
    }
}

extension NoteWindow: NSTextViewDelegate {
    public func textDidChange(_ notification: Notification) {
        scheduleAutoSave()
    }
}

/// Container view that allows window dragging from any position
final class DraggableView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Scroll view that allows window dragging from empty areas
final class DraggableScrollView: NSScrollView {
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
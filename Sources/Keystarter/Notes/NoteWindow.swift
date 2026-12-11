// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// A floating note window.
final class NoteWindow: NSPanel {

    private let noteId: UUID
    private var textView: NSTextView!
    private var containerView: DraggableView!
    private var dragHandle: DragHandleView!
    private var scrollView: DraggableScrollView!
    private var saveTimer: Timer?
    private var isDeleted = false

    static let defaultColor = NSColor(red: 1.0, green: 0.96, blue: 0.6, alpha: 1.0)
    static let handleColor = NSColor(red: 0.88, green: 0.82, blue: 0.35, alpha: 1.0)

    init(noteId: UUID) {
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

        // Set titlebar height for drag area
        toolbar = NSToolbar()
        toolbar?.showsBaselineSeparator = false

        backgroundColor = NoteWindow.defaultColor

        if let frameString = UserDefaults.standard.string(forKey: "note.\(noteId.uuidString).frame") {
            let frame = NSRectFromString(frameString)
            if frame != .zero {
                setFrame(frame, display: false)
            }
        }

        minSize = NSSize(width: 150, height: 100)
    }
    
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    private func setupViews() {
        let color = NoteWindow.getNoteColor()
        let handleColor = NoteWindow.getHandleColor()
        let font = NoteWindow.getNoteFont()

        let windowWidth = frame.width
        let windowHeight = frame.height
        let titlebarHeight: CGFloat = 34

        // Main container - allows window dragging
        containerView = DraggableView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight))
        containerView.autoresizingMask = [.width, .height]
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = color.cgColor

        // Top drag handle (titlebar area) - darker, can drag
        dragHandle = DragHandleView(frame: NSRect(x: 0, y: windowHeight - titlebarHeight, width: windowWidth, height: titlebarHeight))
        dragHandle.autoresizingMask = [.width, .minYMargin]
        dragHandle.wantsLayer = true
        dragHandle.layer?.backgroundColor = handleColor.cgColor
        containerView.addSubview(dragHandle)

        // Scroll view below titlebar - allows window dragging in empty areas
        scrollView = DraggableScrollView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight - titlebarHeight))
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = color
        scrollView.autoresizingMask = [.width, .height]
        containerView.addSubview(scrollView)

        // Text view
        textView = NSTextView(frame: NSRect(x: 0, y: 0, width: windowWidth - 24, height: windowHeight - titlebarHeight))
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
        textView.textContainerInset = NSSize(width: 8, height: 8)

        scrollView.documentView = textView
        contentView = containerView

        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: self)
    }

    static func getNoteColor() -> NSColor {
        if let colorData = UserDefaults.standard.data(forKey: "note.color"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
            return color
        }
        return defaultColor
    }

    static func getNoteFont() -> NSFont {
        let fontName = UserDefaults.standard.string(forKey: "note.fontName") ?? ""
        let fontSize = UserDefaults.standard.double(forKey: "note.fontSize")
        let size = fontSize > 0 ? CGFloat(fontSize) : 14.0

        if !fontName.isEmpty, let font = NSFont(name: fontName, size: size) {
            return font
        }
        return .systemFont(ofSize: size)
    }

    static func getHandleColor() -> NSColor {
        let color = getNoteColor()
        // Darken the note color for handle
        return NSColor(red: max(color.redComponent - 0.12, 0),
                       green: max(color.greenComponent - 0.14, 0),
                       blue: max(color.blueComponent - 0.25, 0),
                       alpha: 1.0)
    }

    /// Update appearance when settings change.
    func updateAppearance() {
        let color = NoteWindow.getNoteColor()
        let handleColor = NoteWindow.getHandleColor()
        let font = NoteWindow.getNoteFont()

        containerView.layer?.backgroundColor = color.cgColor
        dragHandle.layer?.backgroundColor = handleColor.cgColor
        scrollView.backgroundColor = color
        textView.backgroundColor = color
        textView.font = font
        backgroundColor = color
    }

    private func loadContent() {
        let content = NoteManager.shared.getNoteContent(id: noteId)
        textView.string = content
    }

    func show() {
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
            NoteManager.shared.deleteNote(id: noteId)
        }

        let frameString = NSStringFromRect(frame)
        UserDefaults.standard.set(frameString, forKey: "note.\(noteId.uuidString).frame")

        NoteManager.shared.windowDidClose(id: noteId)

        DispatchQueue.main.async {
            (NSApp.delegate as? AppDelegate)?.refreshNotesMenus()
        }
    }

    private func saveContent() {
        let content = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        if !content.isEmpty {
            NoteManager.shared.saveNote(id: noteId, content: textView.string)
            DispatchQueue.main.async {
                (NSApp.delegate as? AppDelegate)?.refreshNotesMenus()
            }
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
    override func cancelOperation(_ sender: Any?) {
        // Do nothing - let textView handle Esc normally (e.g., deselect text)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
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
            NoteManager.shared.createNewNote()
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
        // NSTextView handles these through NSResponder actions, not performKeyEquivalent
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
            // Check for Shift+Cmd+Z for redo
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
            NoteManager.shared.deleteNote(id: self.noteId)
            NoteManager.shared.windowDidClose(id: self.noteId)
            self.close()

            DispatchQueue.main.async {
                (NSApp.delegate as? AppDelegate)?.refreshNotesMenus()
            }
        }
    }
}

extension NoteWindow: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) {
        scheduleAutoSave()
    }
}

/// View that allows window dragging
final class DragHandleView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
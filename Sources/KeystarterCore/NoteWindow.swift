// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import WebKit

/// A floating note window with Markdown support and edit/preview toggle.
public final class NoteWindow: NSPanel {

    private let noteId: UUID
    private var textView: NSTextView!
    private var webView: WKWebView!
    private var containerView: DraggableView!
    private var scrollView: DraggableScrollView!
    private var saveTimer: Timer?
    private var isDeleted = false
    
    // Edit/Preview toggle
    private var isPreviewMode = false
    private var toggleButton: NSButton!
    private var titleBarContainer: NSView!

    public static let defaultLightColor = NSColor(red: 1.0, green: 0.96, blue: 0.6, alpha: 1.0)
    public static let defaultDarkColor = NSColor(red: 0.2, green: 0.22, blue: 0.25, alpha: 1.0)
    public static let defaultColor = defaultLightColor  // Legacy compatibility

    public init(noteId: UUID) {
        self.noteId = noteId

        super.init(contentRect: NSRect(x: 100, y: 100, width: 300, height: 200),
                   styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                   backing: .buffered,
                   defer: false)

        setupWindow()
        setupTitleBar()
        setupViews()
        loadContent()
    }

    private func setupWindow() {
        level = .normal
        // Default collectionBehavior - window stays in its own space, won't overlay fullscreen apps
        collectionBehavior = []
        hidesOnDeactivate = false
        isMovableByWindowBackground = true

        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        setContentBorderThickness(0, for: .minY)

        // Use appropriate default color for current appearance
        backgroundColor = NoteWindow.getNoteColor()

        if let frameString = UserDefaults.standard.string(forKey: "note.\(noteId.uuidString).frame") {
            let frame = NSRectFromString(frameString)
            if frame != .zero {
                setFrame(frame, display: false)
            }
        }

        minSize = NSSize(width: 150, height: 100)

        // Listen for appearance changes (distributed notification for system theme)
        DistributedNotificationCenter.default.addObserver(
            self,
            selector: #selector(systemAppearanceChanged),
            name: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil
        )
    }

    @objc private func systemAppearanceChanged() {
        // Always update appearance when system theme changes
        updateAppearance()
    }

    deinit {
        DistributedNotificationCenter.default.removeObserver(self)
    }
    
    private func setupTitleBar() {
        titleBarContainer = NSView(frame: NSRect(x: 0, y: frame.height - 28, width: frame.width, height: 28))
        titleBarContainer.autoresizingMask = [.width, .minYMargin]
        titleBarContainer.wantsLayer = true
        
        toggleButton = NSButton(frame: NSRect(x: titleBarContainer.frame.width - 36, y: 2, width: 32, height: 24))
        toggleButton.autoresizingMask = [.minXMargin, .minYMargin]
        toggleButton.bezelStyle = .rounded
        toggleButton.isBordered = false
        toggleButton.imagePosition = .imageOnly
        toggleButton.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Preview")
        toggleButton.action = #selector(togglePreviewMode)
        toggleButton.target = self
        titleBarContainer.addSubview(toggleButton)
    }
    
    @objc private func togglePreviewMode() {
        isPreviewMode.toggle()
        updateToggleButton()
        
        if isPreviewMode {
            renderMarkdown()
            // Delay view switch slightly to allow render
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.updateViewMode()
            }
        } else {
            updateViewMode()
        }
    }
    
    private func updateToggleButton() {
        toggleButton.image = isPreviewMode
            ? NSImage(systemSymbolName: "pencil", accessibilityDescription: "Edit")
            : NSImage(systemSymbolName: "eye", accessibilityDescription: "Preview")
    }
    
    private func updateViewMode() {
        if isPreviewMode {
            scrollView.removeFromSuperview()
            containerView.addSubview(webView)
            webView.frame = NSRect(x: 0, y: 0, width: containerView.frame.width, height: containerView.frame.height - 28)
        } else {
            webView.removeFromSuperview()
            containerView.addSubview(scrollView)
            scrollView.frame = NSRect(x: 0, y: 0, width: containerView.frame.width, height: containerView.frame.height - 28)
        }
    }

    override public var canBecomeKey: Bool { true }
    override public var canBecomeMain: Bool { true }

    private func setupViews() {
        let color = NoteWindow.getNoteColor()
        let font = NoteWindow.getNoteFont()

        let windowWidth = frame.width
        let windowHeight = frame.height
        let contentHeight = windowHeight - 28

        // Main container
        containerView = DraggableView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight))
        containerView.autoresizingMask = [.width, .height]
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = color.cgColor

        // Scroll view for edit mode
        scrollView = DraggableScrollView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: contentHeight))
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = color
        scrollView.autoresizingMask = [.width, .height]
        containerView.addSubview(scrollView)

        // Edit text view
        textView = NSTextView(frame: NSRect(x: 0, y: 0, width: windowWidth - 24, height: contentHeight))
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
        textView.textColor = .labelColor  // System-adaptive color
        textView.insertionPointColor = .labelColor
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainerInset = NSSize(width: 7, height: 5)
        
        // Make text container width track the scroll view width
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: windowWidth - 24, height: .greatestFiniteMagnitude)
        textView.autoresizingMask = [.width, .height]

        scrollView.documentView = textView

        // WebView for preview mode
        let config = WKWebViewConfiguration()
        let prefs = WKPreferences()
        prefs.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.preferences = prefs
        
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: windowWidth, height: contentHeight), configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.wantsLayer = true
        webView.layer?.backgroundColor = color.cgColor

        contentView = containerView
        containerView.addSubview(titleBarContainer)

        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: self)
        
        registerForDraggedTypes([.png, .tiff, .fileURL, .URL])
    }
    
    // MARK: - Drag and Drop
    
    public func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            for url in urls {
                if url.isFileURL, let image = NSImage(contentsOf: url) {
                    insertImage(image)
                    return true
                }
            }
        }
        
        if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff),
           let image = NSImage(data: data) {
            insertImage(image)
            return true
        }
        
        return false
    }
    
    public func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return .copy
    }
    
    private func insertImage(_ image: NSImage) {
        guard let filename = NoteDataManager.shared.saveImage(image) else { return }
        
        let imageMarkdown = "![](images/\(filename))"
        
        if let selectedRange = textView.selectedRanges.first as? NSRange {
            textView.insertText(imageMarkdown, replacementRange: selectedRange)
        } else {
            textView.insertText(imageMarkdown, replacementRange: .init(location: 0, length: 0))
        }
        
        saveContent()
    }

    public static func getNoteColor(appTheme: String? = nil) -> NSColor {
        // Use provided theme, or read from UserDefaults
        let theme = appTheme ?? UserDefaults.standard.string(forKey: "app.theme") ?? "system"

        // Determine if we should use dark mode
        let isDark: Bool
        switch theme {
        case "dark":
            isDark = true
        case "light":
            isDark = false
        default: // "system"
            isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }

        let key = isDark ? "note.darkColor" : "note.lightColor"
        let defaultColor = isDark ? defaultDarkColor : defaultLightColor

        if let colorData = UserDefaults.standard.data(forKey: key),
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

    public func updateAppearance(theme: String? = nil) {
        let color = NoteWindow.getNoteColor(appTheme: theme)
        let font = NoteWindow.getNoteFont()

        containerView.layer?.backgroundColor = color.cgColor
        scrollView.backgroundColor = color
        textView.backgroundColor = color
        textView.font = font
        backgroundColor = color

        // Set text color based on background luminance
        let luminance = (color.redComponent * 0.299 + color.greenComponent * 0.587 + color.blueComponent * 0.114)
        let textColor: NSColor = luminance < 0.5 ? .labelColor : NSColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1.0)
        textView.textColor = textColor
        textView.insertionPointColor = textColor

        if isPreviewMode {
            renderMarkdown()
        }
    }

    private func loadContent() {
        let content = NoteDataManager.shared.getNoteContent(id: noteId)
        textView.string = content
    }
    
    private func renderMarkdown() {
        let content = textView.string
        let color = NoteWindow.getNoteColor()
        let font = NoteWindow.getNoteFont()
        
        let html = buildHTML(markdown: content, bgColor: color, fontSize: font.pointSize)
        webView.loadHTMLString(html, baseURL: nil)
    }
    
    private func buildHTML(markdown: String, bgColor: NSColor, fontSize: CGFloat) -> String {
        let imagesPath = NoteDataManager.shared.imagesDirectory.path

        // Determine if background is dark (luminance < 0.5)
        let luminance = (bgColor.redComponent * 0.299 + bgColor.greenComponent * 0.587 + bgColor.blueComponent * 0.114)
        let isDark = luminance < 0.5
        let textColor = isDark ? "#e0e0e0" : "#333"
        let borderColor = isDark ? "#555" : "#999"
        let hrColor = isDark ? "#444" : "#ccc"
        let codeBg = isDark ? "rgba(255,255,255,0.1)" : "rgba(0,0,0,0.08)"
        let thBg = isDark ? "rgba(255,255,255,0.08)" : "rgba(0,0,0,0.05)"

        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="UTF-8">
        <style>
        body {
            font-family: -apple-system, BlinkMacSystemFont, sans-serif;
            font-size: \(fontSize)px;
            line-height: 1.5;
            background: transparent;
            padding: 8px;
            margin: 0;
            color: \(textColor);
        }
        h1 { font-size: \(fontSize + 6)px; font-weight: bold; margin: 0.5em 0; }
        h2 { font-size: \(fontSize + 4)px; font-weight: bold; margin: 0.5em 0; }
        h3 { font-size: \(fontSize + 2)px; font-weight: bold; margin: 0.5em 0; }
        h4 { font-size: \(fontSize)px; font-weight: bold; margin: 0.5em 0; }
        p { margin: 0.3em 0; }
        hr { border: none; border-top: 1px solid \(hrColor); margin: 1em 0; }
        code {
            font-family: "SF Mono", Menlo, monospace;
            background: \(codeBg);
            padding: 0 4px;
            border-radius: 3px;
        }
        table {
            border-collapse: collapse;
            width: 100%;
            margin: 0.5em 0;
        }
        th, td {
            border: 1px solid \(borderColor);
            padding: 4px 8px;
            text-align: left;
        }
        th { background: \(thBg); font-weight: bold; }
        img { max-width: 100%; height: auto; margin: 4px 0; }
        </style>
        </head>
        <body>
        <script>
        const imagesPath = "\(imagesPath)";
        const md = `\(markdown.escapedForJavaScript())`;
        
        function parseMarkdown(text) {
            let html = text;
            
            // Escape HTML
            html = html.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
            
            // Code blocks
            html = html.replace(/`([^`]+)`/g, '<code>$1</code>');
            
            // Bold
            html = html.replace(/\\*\\*(.+?)\\*\\*/g, '<strong>$1</strong>');
            html = html.replace(/__(.+?)__/g, '<strong>$1</strong>');
            
            // Italic
            html = html.replace(/(?<!\\*)\\*(.+?)\\*(?!\\*)/g, '<em>$1</em>');
            html = html.replace(/_(.+?)_/g, '<em>$1</em>');
            
            // Images: ![](images/xxx.png) -> actual file path
            html = html.replace(/!\\[.*?\\]\\(images\\/([^)]+)\\)/g, '<img src="file://' + imagesPath + '/$1">');
            
            // Links
            html = html.replace(/\\[([^\\]]+)\\]\\(([^)]+)\\)/g, '<a href="$2">$1</a>');
            
            // Tables
            html = parseTables(html);
            
            // Horizontal rules
            html = html.replace(/^\\s*---\\s*$/gm, '<hr>');
            html = html.replace(/^\\s*\\*\\*\\*\\s*$/gm, '<hr>');
            
            // Headers
            html = html.replace(/^#### (.+)$/gm, '<h4>$1</h4>');
            html = html.replace(/^### (.+)$/gm, '<h3>$1</h3>');
            html = html.replace(/^## (.+)$/gm, '<h2>$1</h2>');
            html = html.replace(/^# (.+)$/gm, '<h1>$1</h1>');
            
            // Paragraphs
            html = html.split('\\n\\n').map(p => {
                if (p.startsWith('<h') || p.startsWith('<table') || p.startsWith('<hr') || p.startsWith('<img')) {
                    return p;
                }
                return '<p>' + p.replace(/\\n/g, '<br>') + '</p>';
            }).join('\\n');
            
            return html;
        }
        
        function parseTables(html) {
            const lines = html.split('\\n');
            let result = [];
            let inTable = false;
            let tableLines = [];
            
            for (let line of lines) {
                if (line.includes('|') && (line.startsWith('|') || line.trim().startsWith('|'))) {
                    if (!inTable) {
                        inTable = true;
                        tableLines = [];
                    }
                    tableLines.push(line);
                } else {
                    if (inTable) {
                        result.push(buildTable(tableLines));
                        inTable = false;
                        tableLines = [];
                    }
                    result.push(line);
                }
            }
            
            if (inTable && tableLines.length > 0) {
                result.push(buildTable(tableLines));
            }
            
            return result.join('\\n');
        }
        
        function buildTable(lines) {
            // Filter separator rows
            const rows = lines.filter(line => {
                const clean = line.replace(/[\\|\\-:]/g, '').trim();
                return clean.length > 0;
            });
            
            if (rows.length === 0) return '';
            
            let html = '<table>\\n';
            
            for (let i = 0; i < rows.length; i++) {
                const cells = rows[i].split('|')
                    .map(c => c.trim())
                    .filter(c => c.length > 0);
                
                const tag = i === 0 ? 'th' : 'td';
                html += '<tr>' + cells.map(c => '<' + tag + '>' + c + '</' + tag + '>').join('') + '</tr>\\n';
            }
            
            html += '</table>';
            return html;
        }
        
        document.body.innerHTML = parseMarkdown(md);
        </script>
        </body>
        </html>
        """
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

        DistributedNotificationCenter.default().post(
            name: NoteNotification.noteDeleted,
            object: nil,
            userInfo: [NoteNotification.Key.noteId: noteId.uuidString]
        )
        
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

    override public func cancelOperation(_ sender: Any?) {
        // Do nothing
    }

    override public func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }

        let key = event.charactersIgnoringModifiers ?? ""

        switch key {
        case "w":
            close()
            return true
        case "n":
            let messageData = NoteIPC.createMessage(type: .createNote)
            if let port = CFMessagePortCreateRemote(nil, NoteIPC.portName as CFString) {
                CFMessagePortSendRequest(port, 0, messageData as CFData, 1.0, 1.0, nil, nil)
            }
            return true
        case "s":
            saveContent()
            return true
        case "p":
            togglePreviewMode()
            return true
        default:
            break
        }

        if event.keyCode == 51 {
            deleteNote()
            return true
        }

        // In preview mode, allow select and copy
        if isPreviewMode {
            switch key.lowercased() {
            case "a":
                webView.evaluateJavaScript("window.getSelection().selectAllChildren(document.body)", completionHandler: nil)
                return true
            case "c":
                webView.evaluateJavaScript("window.getSelection().toString()") { result, _ in
                    if let text = result as? String, !text.isEmpty {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        pasteboard.setString(text, forType: .string)
                    }
                }
                return true
            default:
                break
            }
            return super.performKeyEquivalent(with: event)
        }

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

extension NoteWindow: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url {
            if url.scheme == "file" {
                decisionHandler(.allow)
            } else if url.scheme == "about" {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        } else {
            decisionHandler(.allow)
        }
    }
}

/// Container view that allows window dragging
final class DraggableView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder: has not been implemented")
    }
}

/// Scroll view that allows window dragging
final class DraggableScrollView: NSScrollView {
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder: has not been implemented")
    }
}

extension String {
    func escapedForJavaScript() -> String {
        return self
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "`", with: "\\`")
            .replacingOccurrences(of: "$", with: "\\$")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
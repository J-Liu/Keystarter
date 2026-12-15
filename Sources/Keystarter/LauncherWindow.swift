// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import Carbon

/// A flipped NSView where Y=0 is at the top (for scroll views to start at top)
private class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Custom search field to adjust search icon position
private class CustomSearchField: NSSearchField {
    var iconVerticalOffset: CGFloat = 0

    override func layout() {
        super.layout()

        // Adjust search button (magnifying glass) position
        for subview in subviews {
            if let button = subview as? NSButton {
                // This is likely the search button or cancel button
                var frame = button.frame
                frame.origin.y -= iconVerticalOffset
                button.frame = frame
            }
        }
    }
}

/// A borderless, centered, floating window that hosts the launcher UI.
/// Hides automatically when it loses focus.
final class LauncherWindow: NSWindow {

    private var container: NSVisualEffectView!
    private var searchField: NSSearchField!
    private var tableView: NSTableView!
    private var scrollView: NSScrollView!
    private var previewScrollView: NSScrollView!
    private var previewTextView: NSTextView!
    private var gridView: FlippedView!
    private var gridScrollView: NSScrollView!
    private var isSearchMode = false

    /// Grid selection mode (when no search input, arrow keys enter this mode)
    private var isGridSelectMode = false
    private var selectedGridIndex: Int = 0
    private var gridAppItems: [LaunchItem] = []  // Apps currently displayed in grid
    private var gridItemViews: [NSView] = []  // Grid item views for highlighting

    /// Data source for the result list.
    private var results: [LaunchItem] = []
    private var filteredResults: [LaunchItem] = []

    /// Input history for command recall
    private var inputHistory: [String] = []
    private var historyIndex: Int = -1
    private var currentInput: String = ""

    /// Autocomplete suggestions
    private var autocompleteSuggestions: [String] = []
    private var isAutocompleteMode = false

    /// Saved input source for restoration
    private var savedInputSource: TISInputSource?

    /// Debounce for search
    private var searchDebounceWorkItem: DispatchWorkItem?
    private let searchQueue = DispatchQueue(label: "com.keystarter.search", qos: .userInitiated)
    private var currentSearchId = 0

    /// Flag to prevent global click from interfering with Dock click
    var isHandlingDockClick = false

    /// File search session for auto-triggered file search
    private var fileSearchSession = FileSearchSession()
    private var fileSearchRevision = 0
    private var fileSearchResults: [LaunchItem] = []

    /// File content search session
    private var fileContentSearchSession = FileSearchSession()
    private var fileContentSearchRevision = 0
    private var fileContentSearchResults: [LaunchItem] = []

    /// File system monitors for app directories
    private var appDirectoryMonitors: [DispatchSourceFileSystemObject] = []

    init() {
        // Initial frame: centered, fixed size
        let screenFrame = NSScreen.main?.visibleFrame ?? .zero
        let width: CGFloat = 800
        let height: CGFloat = screenFrame.height * 0.6
        let x = screenFrame.midX - width / 2
        let y = screenFrame.midY - height / 2 + 100
        let frame = NSRect(x: x, y: y, width: width, height: height)

        super.init(
            contentRect: frame,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        // Window appearance
        self.level = .floating
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.isMovableByWindowBackground = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        setupUI()

        // Monitor app directories for changes (new/uninstalled apps)
        setupAppDirectoryMonitoring()
        
        // Monitor download progress
        setupDownloadProgressMonitoring()

        // Monitor for clicks outside window to auto-hide
        NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self = self, self.isVisible else { return }
            // Skip if we're handling a Dock click (prevent race condition)
            guard !self.isHandlingDockClick else { return }
            let clickPoint = event.locationInWindow
            let windowFrame = self.frame
            // If click is outside window, hide it
            if !windowFrame.contains(clickPoint) {
                self.hide()  // Use hide() to restore input source
            }
        }

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isVisible else { return event }

            // Esc - close window or exit grid select mode
            if event.keyCode == 53 {
                if self.isGridSelectMode {
                    self.isGridSelectMode = false
                    self.updateGridSelectionHighlight()
                    return nil
                }
                self.hide()
                return nil
            }

            // Cmd+W - close window
            if event.modifierFlags.contains(.command) && event.keyCode == 13 {
                self.hide()
                return nil
            }

            // Handle WASD and HJKL for grid selection (only when already in select mode)
            if self.isGridSelectMode {
                let chars = event.characters?.lowercased() ?? ""
                let handled: Bool

                switch event.keyCode {
                // WASD
                case 13: // W - up
                    handled = chars == "w"
                    if handled { self.moveGridSelection(rows: -1) }
                case 1: // S - down
                    handled = chars == "s"
                    if handled { self.moveGridSelection(rows: 1) }
                case 0: // A - left
                    handled = chars == "a"
                    if handled { self.moveGridSelection(columns: -1) }
                case 2: // D - right
                    handled = chars == "d"
                    if handled { self.moveGridSelection(columns: 1) }
                // HJKL
                case 4: // H - left
                    handled = chars == "h"
                    if handled { self.moveGridSelection(columns: -1) }
                case 38: // J - down
                    handled = chars == "j"
                    if handled { self.moveGridSelection(rows: 1) }
                case 40: // K - up
                    handled = chars == "k"
                    if handled { self.moveGridSelection(rows: -1) }
                case 37: // L - right
                    handled = chars == "l"
                    if handled { self.moveGridSelection(columns: 1) }
                default:
                    handled = false
                }

                if handled {
                    return nil
                }
            }

            // Handle standard editing commands manually for the search field
            if let fieldEditor = self.searchField.currentEditor() {
                // Tab - autocomplete
                if event.keyCode == 48 {
                    self.performAutocomplete()
                    return nil
                }

                if event.modifierFlags.contains(.command) {
                    // Cmd+C - copy
                    if event.keyCode == 8 {
                        fieldEditor.copy(nil)
                        return nil
                    }
                    // Cmd+V - paste
                    if event.keyCode == 9 {
                        fieldEditor.paste(nil)
                        return nil
                    }
                    // Cmd+X - cut
                    if event.keyCode == 7 {
                        fieldEditor.cut(nil)
                        return nil
                    }
                    // Cmd+A - select all
                    if event.keyCode == 0 {
                        fieldEditor.selectAll(nil)
                        return nil
                    }
                    // Cmd+Z - undo
                    if event.keyCode == 6 && !event.modifierFlags.contains(.shift) {
                        (fieldEditor as? NSTextView)?.undoManager?.undo()
                        return nil
                    }
                    // Cmd+Shift+Z - redo
                    if event.keyCode == 6 && event.modifierFlags.contains(.shift) {
                        (fieldEditor as? NSTextView)?.undoManager?.redo()
                        return nil
                    }
                }
            }

            return event
        }

        // Listen for translation completion
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshResults),
            name: .translationComplete,
            object: nil
        )

        loadApplications()
    }

    @objc private func openSettings() {
        hide()
        (NSApp.delegate as? AppDelegate)?.showSettings()
    }

    // MARK: - Autocomplete

    /// Get autocomplete suggestions based on current input
    private func getAutocompleteSuggestions(for input: String) -> [String] {
        guard !input.isEmpty else { return [] }

        var suggestions: [String] = []
        let lowercasedInput = input.lowercased()

        // Plugin keywords
        let pluginKeywords = ["dict", "tr", "calc", "kill", "sleep", "lock", "empty trash", "restart", "shutdown", "logout", "ip", "stock", "convert"]
        for keyword in pluginKeywords {
            if keyword.hasPrefix(lowercasedInput) {
                suggestions.append(keyword)
            }
        }

        // App names
        for app in results {
            let appName = app.name.lowercased()
            if appName.hasPrefix(lowercasedInput) {
                suggestions.append(app.name)
            }
        }

        // Remove duplicates and limit to 10
        return Array(Set(suggestions).sorted()).prefix(10).map { $0 }
    }

    /// Perform autocomplete
    private func performAutocomplete() {
        let currentText = searchField.stringValue
        guard !currentText.isEmpty else { return }

        if autocompleteSuggestions.isEmpty || !isAutocompleteMode {
            // First Tab press - get suggestions
            autocompleteSuggestions = getAutocompleteSuggestions(for: currentText)
            isAutocompleteMode = true
        }

        guard !autocompleteSuggestions.isEmpty else { return }

        // Complete with the first suggestion
        let completion = autocompleteSuggestions[0]
        searchField.stringValue = completion
        searchField.currentEditor()?.selectedRange = NSRange(location: completion.count, length: 0)

        // Update suggestions to show all matches
        filterResults(with: completion)
    }

    // MARK: - Input History

    /// Save current input to history
    private func saveToHistory() {
        let text = searchField.stringValue
        guard !text.isEmpty else { return }

        // Remove if already exists
        inputHistory.removeAll { $0 == text }
        // Add to front
        inputHistory.insert(text, at: 0)
        // Limit history size
        if inputHistory.count > 50 {
            inputHistory = Array(inputHistory.prefix(50))
        }
        historyIndex = -1
    }

    /// Navigate to previous input in history
    private func navigateHistoryUp() {
        guard !inputHistory.isEmpty else { return }

        if historyIndex == -1 {
            // Save current input before navigating
            currentInput = searchField.stringValue
        }

        if historyIndex < inputHistory.count - 1 {
            historyIndex += 1
            searchField.stringValue = inputHistory[historyIndex]
            searchField.currentEditor()?.selectedRange = NSRange(location: searchField.stringValue.count, length: 0)
            filterResults(with: searchField.stringValue)
        }
    }

    /// Navigate to next input in history
    private func navigateHistoryDown() {
        if historyIndex > 0 {
            historyIndex -= 1
            searchField.stringValue = inputHistory[historyIndex]
            searchField.currentEditor()?.selectedRange = NSRange(location: searchField.stringValue.count, length: 0)
            filterResults(with: searchField.stringValue)
        } else if historyIndex == 0 {
            // Return to current input
            historyIndex = -1
            searchField.stringValue = currentInput
            searchField.currentEditor()?.selectedRange = NSRange(location: searchField.stringValue.count, length: 0)
            filterResults(with: searchField.stringValue)
        }
    }

    // MARK: - UI Setup

    private func setupUI() {
        // Load appearance settings
        AppearanceSettings.load()

        // Container as subview with rounded corners (NSWindowStyles pattern)
        container = NSVisualEffectView(frame: contentView!.bounds)
        container.translatesAutoresizingMaskIntoConstraints = false
        container.material = AppearanceSettings.material.nsMaterial
        container.blendingMode = .behindWindow
        container.state = .active
        container.wantsLayer = true
        container.layer?.cornerRadius = AppearanceSettings.cornerRadius
        container.alphaValue = AppearanceSettings.opacity

        // Add as subview (not replacing contentView) - allows window shadow to work
        contentView?.addSubview(container)

        // Pin to edges with Auto Layout
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: contentView!.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: contentView!.trailingAnchor),
            container.topAnchor.constraint(equalTo: contentView!.topAnchor),
            container.bottomAnchor.constraint(equalTo: contentView!.bottomAnchor)
        ])

        // Use window frame dimensions for initial layout
        let viewWidth = frame.width
        let viewHeight = frame.height

        // Search field with custom class for icon position adjustment
        searchField = CustomSearchField(frame: NSRect(
            x: 16,
            y: viewHeight - 56,
            width: viewWidth - 64,
            height: 40
        ))
        searchField.autoresizingMask = [.maxYMargin]
        searchField.font = .systemFont(ofSize: 20)
        searchField.focusRingType = .none
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searchFieldChanged)
        searchField.sendsSearchStringImmediately = true

        // Set icon vertical offset (positive = move down)
        if let customField = searchField as? CustomSearchField {
            customField.iconVerticalOffset = 0  // Make icon for visual centering
        }

        if let cell = searchField.cell as? NSSearchFieldCell {
            cell.sendsWholeSearchString = false
            cell.sendsSearchStringImmediately = true
        }

        container.addSubview(searchField)

        // Settings button (gear icon)
        let settingsButton = NSButton(frame: NSRect(
            x: viewWidth - 48,
            y: viewHeight - 52,
            width: 32,
            height: 32
        ))
        settingsButton.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")
        settingsButton.bezelStyle = .regularSquare
        settingsButton.isBordered = false
        settingsButton.alphaValue = 0.5
        settingsButton.autoresizingMask = [.minXMargin, .maxYMargin]
        settingsButton.target = self
        settingsButton.action = #selector(openSettings)
        settingsButton.toolTip = "Settings"
        container.addSubview(settingsButton)

        // Grid view (default view)
        setupGridView(container: container, viewWidth: viewWidth, viewHeight: viewHeight)

        // List view (search results)
        setupListView(container: container, viewWidth: viewWidth, viewHeight: viewHeight)

        // Preview panel (right side)
        previewScrollView = NSScrollView(frame: NSRect(
            x: 500,
            y: 16,
            width: viewWidth - 516,
            height: viewHeight - 80
        ))
        previewScrollView.autoresizingMask = [.width, .height]
        previewScrollView.hasVerticalScroller = true
        previewScrollView.drawsBackground = false
        previewScrollView.borderType = .noBorder

        previewTextView = NSTextView(frame: previewScrollView.bounds)
        previewTextView.isEditable = false
        previewTextView.isSelectable = true
        previewTextView.drawsBackground = false
        previewTextView.font = .systemFont(ofSize: 14)
        previewTextView.textContainerInset = NSSize(width: 8, height: 8)

        // Add double-click gesture for executing action
        let doubleClickGesture = NSClickGestureRecognizer(target: self, action: #selector(previewDoubleClicked))
        doubleClickGesture.numberOfClicksRequired = 2
        previewTextView.addGestureRecognizer(doubleClickGesture)

        previewScrollView.documentView = previewTextView
        container.addSubview(previewScrollView)
    }

    private func setupGridView(container: NSView, viewWidth: CGFloat, viewHeight: CGFloat) {
        gridScrollView = NSScrollView(frame: NSRect(
            x: 16,
            y: 16,
            width: viewWidth - 32,
            height: viewHeight - 80
        ))
        gridScrollView.autoresizingMask = [.width, .height]
        gridScrollView.hasVerticalScroller = true
        gridScrollView.drawsBackground = false
        gridScrollView.borderType = .noBorder

        gridView = FlippedView(frame: gridScrollView.bounds)
        gridScrollView.documentView = gridView
        container.addSubview(gridScrollView)
    }

    private func setupListView(container: NSView, viewWidth: CGFloat, viewHeight: CGFloat) {
        scrollView = NSScrollView(frame: NSRect(
            x: 16,
            y: 16,
            width: viewWidth - 320,
            height: viewHeight - 80
        ))
        scrollView.autoresizingMask = [.maxXMargin, .height]
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.isHidden = true

        tableView = NSTableView(frame: scrollView.bounds)
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.rowHeight = 48
        tableView.selectionHighlightStyle = .regular
        tableView.delegate = self
        tableView.dataSource = self
        tableView.target = self
        tableView.action = #selector(tableClicked)
        tableView.doubleAction = #selector(tableDoubleClicked)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        column.width = viewWidth - 320
        tableView.addTableColumn(column)

        scrollView.documentView = tableView
        container.addSubview(scrollView)
    }

    // MARK: - Input Source Management

    /// Save current input source immediately
    private func saveCurrentInputSource() {
        if let currentSource = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() {
            savedInputSource = currentSource
        }
    }

    /// Switch to English input source
    private func switchToEnglishInput() {
        // Find English input source (ASCII-capable keyboard layout)
        guard let inputSources = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource] else { return }

        // Priority: ABC > US > any ASCII-capable layout
        var abcSource: TISInputSource?
        var usSource: TISInputSource?
        var asciiSource: TISInputSource?

        for source in inputSources {
            guard let sourceID = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { continue }
            let sourceIDString = Unmanaged<CFString>.fromOpaque(sourceID).takeUnretainedValue() as String

            // Check if it's a keyboard layout (not IME)
            guard let category = TISGetInputSourceProperty(source, kTISPropertyInputSourceCategory) else { continue }
            let categoryString = Unmanaged<CFString>.fromOpaque(category).takeUnretainedValue() as String
            guard categoryString == kTISCategoryKeyboardInputSource as String else { continue }

            // Check if ASCII-capable (English)
            let isASCIICapable = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsASCIICapable) != nil

            if sourceIDString == "com.apple.keylayout.ABC" {
                abcSource = source
            } else if sourceIDString == "com.apple.keylayout.US" {
                usSource = source
            } else if isASCIICapable && asciiSource == nil {
                asciiSource = source
            }
        }

        // Select the best available English input
        if let source = abcSource ?? usSource ?? asciiSource {
            TISSelectInputSource(source)
        }
    }

    /// Restore previously saved input source
    private func restoreInputSource() {
        guard let savedSource = savedInputSource else { return }
        // Only restore once, then clear
        savedInputSource = nil
        TISSelectInputSource(savedSource)
    }

    // MARK: - Show / Hide

    /// Toggle visibility. If visible, hide. If hidden, show and focus.
    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        // Ensure apps are loaded (first call or after changes)
        if results.isEmpty {
            loadApplications()
        }

        // Save current input source immediately before any async operations
        saveCurrentInputSource()

        // Update appearance from settings
        AppearanceSettings.load()
        container.layer?.cornerRadius = AppearanceSettings.cornerRadius
        container.alphaValue = AppearanceSettings.opacity

        // Don't switch input source here - wait until window has focus
        isHandlingDockClick = true

        // Reset search
        searchField.stringValue = ""
        isSearchMode = false
        isGridSelectMode = false
        selectedGridIndex = 0
        gridScrollView.isHidden = false
        scrollView.isHidden = true
        previewScrollView.isHidden = true // Hide preview in grid mode
        updateGridView()
        previewTextView.string = ""

        // Reset autocomplete and history
        isAutocompleteMode = false
        autocompleteSuggestions = []
        historyIndex = -1
        currentInput = ""

        // Center on the screen with mouse cursor (multi-monitor support)
        centerOnMouseScreen()

        makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        makeFirstResponder(searchField)

        // Switch to English input after window gains focus
        DispatchQueue.main.async {
            self.switchToEnglishInput()
        }

        // Clear the flag after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.isHandlingDockClick = false
        }
    }

    func hide() {
        guard isVisible else { return }
        isHandlingDockClick = true
        orderOut(nil)
        // Restore input source immediately after hiding
        restoreInputSource()
        // Normalize scores in background (prevents overflow, preserves ordering)
        DispatchQueue.global(qos: .utility).async {
            LaunchHistory.shared.normalizeScores()
        }
        // Clear the flag after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.isHandlingDockClick = false
        }
    }

    /// Center the window on the screen where the mouse cursor is located.
    private func centerOnMouseScreen() {
        let mouseLoc = NSEvent.mouseLocation
        let screens = NSScreen.screens

        // Find the screen containing the mouse
        let targetScreen = screens.first { screen in
            let frame = screen.frame
            return mouseLoc.x >= frame.minX && mouseLoc.x <= frame.maxX &&
                   mouseLoc.y >= frame.minY && mouseLoc.y <= frame.maxY
        } ?? NSScreen.main

        guard let screen = targetScreen else { return }
        let screenFrame = screen.visibleFrame

        let width = AppearanceSettings.windowWidth
        let height = AppearanceSettings.windowHeight
        let x = screenFrame.minX + (screenFrame.width - width) / 2
        let y = screenFrame.minY + (screenFrame.height - height) / 2

        setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: - Focus Handling

    override func resignKey() {
        super.resignKey()
        // Always restore input source when window loses key status
        // This handles all cases: click outside, app switch, window close, etc.
        restoreInputSource()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // MARK: - Actions

    @objc private func searchFieldChanged() {
        // Reset autocomplete mode when user types
        isAutocompleteMode = false
        autocompleteSuggestions = []
        scheduleSearch(query: searchField.stringValue)
    }

    private func scheduleSearch(query: String) {
        // Cancel previous search
        searchDebounceWorkItem?.cancel()

        // If empty, update immediately
        if query.isEmpty {
            filterResultsAsync(query: query, searchId: 0)
            return
        }

        // Debounce: wait 100ms before searching
        let workItem = DispatchWorkItem { [weak self] in
            self?.filterResultsAsync(query: query, searchId: 0)
        }
        searchDebounceWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: workItem)
    }

    private func filterResultsAsync(query: String, searchId: Int) {
        currentSearchId += 1
        let thisSearchId = currentSearchId

        if query.isEmpty {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.currentSearchId == thisSearchId else { return }
                self.applyFilterResults(query: query, merged: [])
            }
            return
        }

        // Run search on background queue
        searchQueue.async { [weak self] in
            guard let self = self else { return }

            // MARK: - Fast results (plugins + apps)
            var fastResults: [LaunchItem] = []

            // 1. Plugin results
            var nonStockPluginResults: [LaunchItem] = []
            var stockPluginResults: [LaunchItem] = []
            if let results = PluginManager.shared.dispatch(query) {
                let allPluginResults = results.map { result in
                    LaunchItem(
                        name: result.title,
                        path: result.subtitle ?? "",
                        type: .command,
                        category: nil,
                        pluginAction: result.action,
                        pluginIcon: result.icon,
                        detailText: result.detailText
                    )
                }

                let isStockQuery = query.lowercased().hasPrefix("stock ") ||
                                  (query.count == 6 && query.allSatisfy { $0.isNumber })

                if isStockQuery {
                    stockPluginResults = allPluginResults
                } else {
                    nonStockPluginResults = allPluginResults
                }
            }

            // 2. App filtering using LauncherIndex (thread-safe)
            let indexResults = LauncherIndex.shared.search(query, limit: 100)
            var appResults: [LaunchItem] = []

            for entry in indexResults {
                // Find matching LaunchItem
                if let item = self.results.first(where: { $0.path == entry.path }) {
                    appResults.append(item)
                } else {
                    // Create new LaunchItem if not found
                    appResults.append(LaunchItem(name: entry.name, path: entry.path, type: .application, category: nil))
                }
            }

            // Secondary sort: match score first, then new apps, then name length
            appResults.sort { a, b in
                let aScore = indexResults.first(where: { $0.path == a.path })?.matchScore ?? 0
                let bScore = indexResults.first(where: { $0.path == b.path })?.matchScore ?? 0

                // Primary: combined score (match + freq)
                if aScore != bScore { return aScore > bScore }

                // Secondary: new apps first
                let aIsNew = AppInstallTracker.shared.isNewlyInstalled(path: a.path)
                let bIsNew = AppInstallTracker.shared.isNewlyInstalled(path: b.path)
                if aIsNew != bIsNew { return aIsNew }

                // Final: name length
                return a.name.count < b.name.count
            }

            // Merge fast results and show immediately
            fastResults += nonStockPluginResults
            fastResults += appResults
            fastResults += stockPluginResults

            // Show fast results immediately
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.currentSearchId == thisSearchId else { return }
                self.applyFilterResults(query: query, merged: fastResults)

                // Auto-trigger file search if results are sparse
                if fastResults.count < 5 {
                    self.triggerFileSearch(query: query, baseResults: fastResults)
                }
            }

            // MARK: - Background results (bookmarks, history, clipboard - no Spotlight)
            // Spotlight removed from main search path for performance

            // 3. Browser bookmarks
            var bookmarkResults: [LaunchItem] = []
            let bookmarkMatches = BrowserBookmarksManager.shared.search(query)
            bookmarkResults = bookmarkMatches.map { bookmark in
                LaunchItem(
                    name: bookmark.title,
                    path: bookmark.url,
                    type: .bookmark,
                    category: nil
                )
            }

            // 4. Browser history
            var historyResults: [LaunchItem] = []
            let historyMatches = BrowserHistoryManager.shared.search(query, limit: 10)
            historyResults = historyMatches.map { history in
                LaunchItem(
                    name: history.title.isEmpty ? history.url : history.title,
                    path: history.url,
                    type: .history,
                    category: nil
                )
            }

            // 5. Clipboard history
            var clipboardResults: [LaunchItem] = []
            let clipboardMatches = ClipboardManager.shared.db.search(query, limit: 5)
            clipboardResults = clipboardMatches.filter { $0.type == "text" }.map { item in
                let preview = item.content.count > 50 ? String(item.content.prefix(50)) + "..." : item.content
                return LaunchItem(
                    name: preview,
                    path: item.content,
                    type: .clipboard,
                    category: nil
                )
            }

            // Merge all results: plugins/apps > files > bookmarks/history > clipboard
            var merged = fastResults

            // File results are updated asynchronously by triggerFileSearch
            // Include current state (may be empty if search hasn't completed yet)
            merged += self.fileSearchResults
            merged += self.fileContentSearchResults

            // Browser bookmarks and history
            merged += bookmarkResults
            merged += historyResults

            // Clipboard (lowest priority)
            merged += clipboardResults

            // Update with complete results
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.currentSearchId == thisSearchId else { return }
                self.applyFilterResults(query: query, merged: merged)
            }
        }
    }

    private func applyFilterResults(query: String, merged: [LaunchItem]) {
        if query.isEmpty {
            isSearchMode = false
            gridScrollView.isHidden = false
            scrollView.isHidden = true
            previewScrollView.isHidden = true
            updateGridView()
            previewTextView.string = ""
            return
        }

        isSearchMode = true
        gridScrollView.isHidden = true
        scrollView.isHidden = false
        previewScrollView.isHidden = false

        filteredResults = merged
        tableView.reloadData()
        if !filteredResults.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        updatePreview()
    }

    /// Auto-trigger file search when app results are sparse.
    private func triggerFileSearch(query: String, baseResults: [LaunchItem]) {
        fileSearchRevision &+= 1
        let thisRevision = fileSearchRevision

        // Clear previous results
        fileSearchResults = []
        fileContentSearchResults = []

        fileSearchSession.search(query: query, mode: .fileName) { [weak self] fileResults in
            guard let self = self, self.fileSearchRevision == thisRevision else { return }

            // Convert file results to LaunchItems
            let fileItems = fileResults.map { result -> LaunchItem in
                let name = result.url.lastPathComponent
                return LaunchItem(
                    name: name,
                    path: result.url.path,
                    type: result.isDirectory ? .folder : .file,
                    category: nil
                )
            }

            // Store file results
            self.fileSearchResults = fileItems

            // Merge and update UI
            self.mergeAllResults(query: query, baseResults: baseResults)

            // If file name results are sparse, trigger content search
            if fileItems.count < 5 {
                self.triggerFileContentSearch(query: query, baseResults: baseResults)
            }
        }
    }

    /// Auto-trigger file content search when file name results are sparse.
    private func triggerFileContentSearch(query: String, baseResults: [LaunchItem]) {
        fileContentSearchRevision &+= 1
        let thisRevision = fileContentSearchRevision

        fileContentSearchSession.search(query: query, mode: .content) { [weak self] contentResults in
            guard let self = self, self.fileContentSearchRevision == thisRevision else { return }

            // Convert content results to LaunchItems
            let contentItems = contentResults.map { result -> LaunchItem in
                let name = result.url.lastPathComponent
                return LaunchItem(
                    name: name,
                    path: result.url.path,
                    type: result.isDirectory ? .folder : .file,
                    category: nil
                )
            }

            // Store content results
            self.fileContentSearchResults = contentItems

            // Merge and update UI
            self.mergeAllResults(query: query, baseResults: baseResults)
        }
    }

    /// Merge all results with correct priority order.
    private func mergeAllResults(query: String, baseResults: [LaunchItem]) {
        var merged = baseResults

        // File name results (higher priority)
        let existingPaths = Set(baseResults.map(\.path))
        for item in fileSearchResults where !existingPaths.contains(item.path) {
            merged.append(item)
        }

        // File content results (lower priority than file name)
        let allExistingPaths = Set(merged.map(\.path))
        for item in fileContentSearchResults where !allExistingPaths.contains(item.path) {
            merged.append(item)
        }

        // Browser bookmarks (load asynchronously on main thread)
        let bookmarkMatches = BrowserBookmarksManager.shared.search(query)
        let bookmarkResults = bookmarkMatches.map { bookmark in
            LaunchItem(name: bookmark.title, path: bookmark.url, type: .bookmark, category: nil)
        }
        let fileAndAppPaths = Set(merged.map(\.path))
        for item in bookmarkResults where !fileAndAppPaths.contains(item.path) {
            merged.append(item)
        }

        // Browser history
        let historyMatches = BrowserHistoryManager.shared.search(query, limit: 10)
        let historyResults = historyMatches.map { history in
            LaunchItem(
                name: history.title.isEmpty ? history.url : history.title,
                path: history.url,
                type: .history,
                category: nil
            )
        }
        let withBookmarks = Set(merged.map(\.path))
        for item in historyResults where !withBookmarks.contains(item.path) {
            merged.append(item)
        }

        // Clipboard (lowest priority)
        let clipboardMatches = ClipboardManager.shared.db.search(query, limit: 5)
        let clipboardResults = clipboardMatches.filter { $0.type == "text" }.map { item in
            let preview = item.content.count > 50 ? String(item.content.prefix(50)) + "..." : item.content
            return LaunchItem(name: preview, path: item.content, type: .clipboard, category: nil)
        }
        let withHistory = Set(merged.map(\.path))
        for item in clipboardResults where !withHistory.contains(item.path) {
            merged.append(item)
        }

        applyFilterResults(query: query, merged: merged)
    }

    private func filterResults(with query: String) {
        scheduleSearch(query: query)
    }

    @objc private func refreshResults() {
        scheduleSearch(query: searchField.stringValue)
    }

    @objc private func tableClicked() {
        // In list mode, just update preview, don't execute
        updatePreview()
    }

    @objc private func tableDoubleClicked() {
        // Double-click executes the action directly
        let row = tableView.clickedRow
        guard row >= 0 && row < filteredResults.count else { return }
        let item = filteredResults[row]
        let path = item.path
        hide()
        DispatchQueue.global(qos: .utility).async {
            LaunchHistory.shared.record(identifier: path)
        }
        item.execute()
    }

    @objc private func previewDoubleClicked() {
        // Double-click on preview executes the selected item's action
        let row = tableView.selectedRow
        guard row >= 0 && row < filteredResults.count else { return }
        let item = filteredResults[row]
        let path = item.path
        hide()
        DispatchQueue.global(qos: .utility).async {
            LaunchHistory.shared.record(identifier: path)
        }
        item.execute()
    }

    /// Execute the currently selected result.
    private func executeSelected() {
        var row = tableView.selectedRow

        // If no selection but results exist, use first item
        if row < 0 && !filteredResults.isEmpty {
            row = 0
        }

        guard row >= 0 && row < filteredResults.count else { return }
        let item = filteredResults[row]
        
        // Don't execute if app is downloading
        guard !AppDownloadProgress.shared.isDownloading(appPath: item.path) else { return }

        // 1. Hide window immediately
        orderOut(nil)
        isHandlingDockClick = true

        // 2. Async: restore input source + cleanup
        DispatchQueue.main.async { [weak self] in
            self?.restoreInputSource()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self?.isHandlingDockClick = false
            }
        }

        // 3. Async: record history + launch app
        DispatchQueue.global(qos: .userInitiated).async {
            LaunchHistory.shared.record(identifier: item.path)
            LaunchHistory.shared.normalizeScores()
            DispatchQueue.main.async {
                item.execute()
            }
        }
    }

    private func executeItem(_ item: LaunchItem) {
        // Don't execute if app is downloading
        guard !AppDownloadProgress.shared.isDownloading(appPath: item.path) else { return }
        
        // 1. Hide window immediately (visual feedback)
        orderOut(nil)
        isHandlingDockClick = true

        // 2. Async: restore input source + cleanup
        DispatchQueue.main.async { [weak self] in
            self?.restoreInputSource()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self?.isHandlingDockClick = false
            }
        }

        // 3. Async: record history + launch app
        DispatchQueue.global(qos: .userInitiated).async {
            LaunchHistory.shared.record(identifier: item.path)
            LaunchHistory.shared.normalizeScores()
            DispatchQueue.main.async {
                item.execute()
            }
        }
    }

    private func updatePreview() {
        if isSearchMode {
            let row = tableView.selectedRow
            guard row >= 0 && row < filteredResults.count else {
                previewTextView.string = ""
                return
            }
            let item = filteredResults[row]
            if let detail = item.detailText, !detail.isEmpty {
                previewTextView.string = detail
            } else {
                previewTextView.string = item.name
            }
        } else {
            previewTextView.string = ""
        }
    }

    // MARK: - Grid View

    private func updateGridView() {
        // Clear existing subviews
        for subview in gridView.subviews {
            subview.removeFromSuperview()
        }

        let itemWidth: CGFloat = 95
        let itemHeight: CGFloat = 95
        let spacing: CGFloat = 10
        let columns = Int(gridView.bounds.width / (itemWidth + spacing))
        let groupHeaderHeight: CGFloat = 24

        // Read grouping preference
        let groupBy = UserDefaults.standard.string(forKey: "launcher.groupBy") ?? "frequency"

        // Filter out hidden apps only in grid view (not search)
        let displayApps = isSearchMode ? results : results.filter { !HiddenAppsManager.shared.isHidden(path: $0.path) }

        // Group apps
        let groupedApps: [(String, [LaunchItem])]
        if groupBy == "letter" {
            groupedApps = Dictionary(grouping: displayApps) { app -> String in
                let firstChar = app.name.prefix(1).uppercased()
                if firstChar.rangeOfCharacter(from: CharacterSet.letters) != nil {
                    return firstChar
                }
                return "#"
            }.sorted { $0.key < $1.key }
        } else if groupBy == "category" {
            // Group by category (function)
            groupedApps = Dictionary(grouping: displayApps) { app -> String in
                app.category ?? "Other"
            }.sorted { $0.key < $1.key }
        } else {
            // Group by frequency (most used)
            let sorted = displayApps.sorted { a, b in
                // Manual score takes priority
                let aManual = LaunchHistory.shared.manualScore(for: a.path)
                let bManual = LaunchHistory.shared.manualScore(for: b.path)
                if aManual != nil && bManual != nil {
                    return aManual! > bManual!
                }
                if aManual != nil || bManual != nil {
                    let aScore = aManual ?? LaunchHistory.shared.effectiveScore(for: a.path)
                    let bScore = bManual ?? LaunchHistory.shared.effectiveScore(for: b.path)
                    return aScore > bScore
                }

                // New + never launched apps first
                let aIsNew = AppInstallTracker.shared.isNewlyInstalled(path: a.path)
                let bIsNew = AppInstallTracker.shared.isNewlyInstalled(path: b.path)
                let aNeverLaunched = LaunchHistory.shared.count(for: a.path) == 0
                let bNeverLaunched = LaunchHistory.shared.count(for: b.path) == 0
                let aIsNewUnopened = aIsNew && aNeverLaunched
                let bIsNewUnopened = bIsNew && bNeverLaunched
                if aIsNewUnopened != bIsNewUnopened { return aIsNewUnopened }

                // Score
                let aScore = LaunchHistory.shared.effectiveScore(for: a.path)
                let bScore = LaunchHistory.shared.effectiveScore(for: b.path)
                if aScore != bScore { return aScore > bScore }

                // Last launched
                let aDate = LaunchHistory.shared.lastLaunched(for: a.path) ?? .distantPast
                let bDate = LaunchHistory.shared.lastLaunched(for: b.path) ?? .distantPast
                if aDate != bDate { return aDate > bDate }

                return a.name < b.name
            }
            groupedApps = [(L("settings.groupBy.frequency"), sorted)]
        }

        // Collect all apps for grid selection
        gridAppItems = groupedApps.flatMap { $0.1 }

        // Calculate total height needed
        var totalHeight: CGFloat = 10 // top padding

        // All apps section - grouped
        for (_, apps) in groupedApps {
            // Only add group header height if there are multiple groups
            if groupedApps.count > 1 {
                totalHeight += groupHeaderHeight // group header
            }
            let rows = Int(ceil(Double(apps.count) / Double(columns)))
            totalHeight += CGFloat(rows) * (itemHeight + spacing)
        }
        totalHeight += 10 // bottom padding

        // Set grid view frame
        let contentHeight = max(gridScrollView.bounds.height, totalHeight)
        gridView.frame = NSRect(x: 0, y: 0, width: gridScrollView.bounds.width, height: contentHeight)

        // Start placing items from top (y=0 with flipped coordinates)
        var y: CGFloat = 10
        var x: CGFloat = 10
        var globalIndex = 0

        // Clear and rebuild grid item views
        gridItemViews = []

        for (groupName, apps) in groupedApps {
            // Group header - skip if only one group (frequency mode)
            if groupedApps.count > 1 {
                let groupLabel = NSTextField(labelWithString: groupName)
                groupLabel.frame = NSRect(x: 10, y: y, width: 200, height: 16)
                groupLabel.font = .systemFont(ofSize: 13, weight: .bold)
                groupLabel.textColor = .labelColor
                gridView.addSubview(groupLabel)
                y += groupHeaderHeight
            }

            x = 10
            var index = 0
            for app in apps {
                let isSelected = isGridSelectMode && globalIndex == selectedGridIndex
                let itemView = createGridItemView(app: app, size: NSSize(width: itemWidth, height: itemHeight), index: globalIndex, isSelected: isSelected)
                itemView.frame = NSRect(x: x, y: y, width: itemWidth, height: itemHeight)
                gridView.addSubview(itemView)
                gridItemViews.append(itemView)

                index += 1
                globalIndex += 1
                x += itemWidth + spacing
                if index % columns == 0 {
                    x = 10
                    y += itemHeight + spacing
                }
            }

            // Reset for next row if not at start
            if index % columns != 0 {
                y += itemHeight + spacing
            }
        }
        // No need to scroll - flipped view naturally starts at top (y=0)
    }

    /// Update grid selection highlight without rebuilding the entire grid
    private func updateGridSelectionHighlight() {
        for (index, view) in gridItemViews.enumerated() {
            let isSelected = isGridSelectMode && index == selectedGridIndex
            if isSelected {
                view.wantsLayer = true
                view.layer?.backgroundColor = NSColor.selectedContentBackgroundColor.withAlphaComponent(0.3).cgColor
                view.layer?.cornerRadius = 8
            } else {
                view.layer?.backgroundColor = NSColor.clear.cgColor
            }
        }
    }

    private func createGridItemView(app: LaunchItem, size: NSSize, index: Int, isSelected: Bool) -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: size.width, height: size.height))
        
        // Check if app is downloading
        let isDownloading = AppDownloadProgress.shared.isDownloading(appPath: app.path)
        let progress = AppDownloadProgress.shared.getProgress(for: app.path) ?? 0

        // Selection highlight background (disabled for downloading apps)
        if isSelected && !isDownloading {
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.selectedContentBackgroundColor.withAlphaComponent(0.3).cgColor
            view.layer?.cornerRadius = 8
        }

        // Icon
        let iconSize: CGFloat = 75
        let imageView = NSImageView(frame: NSRect(
            x: (size.width - iconSize) / 2,
            y: size.height - iconSize - 5,
            width: iconSize,
            height: iconSize
        ))
        imageView.image = app.icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        
        // Apply dim effect if downloading
        if isDownloading {
            imageView.alphaValue = 0.6
        }
        view.addSubview(imageView)
        
        // Progress overlay if downloading
        if isDownloading {
            // Progress bar background
            let progressWidth = iconSize
            let progressHeight: CGFloat = 4
            let progressY = size.height - iconSize - 12
            
            let progressBg = NSView(frame: NSRect(
                x: (size.width - progressWidth) / 2,
                y: progressY,
                width: progressWidth,
                height: progressHeight
            ))
            progressBg.wantsLayer = true
            progressBg.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.3).cgColor
            progressBg.layer?.cornerRadius = 2
            view.addSubview(progressBg)
            
            // Progress bar fill
            let fillWidth = progressWidth * CGFloat(progress)
            let progressFill = NSView(frame: NSRect(
                x: (size.width - progressWidth) / 2,
                y: progressY,
                width: fillWidth,
                height: progressHeight
            ))
            progressFill.wantsLayer = true
            progressFill.layer?.backgroundColor = NSColor.systemBlue.cgColor
            progressFill.layer?.cornerRadius = 2
            view.addSubview(progressFill)
            
            // Progress percentage label
            let percentLabel = NSTextField(labelWithString: "\(Int(progress * 100))%")
            percentLabel.font = .systemFont(ofSize: 9, weight: .medium)
            percentLabel.textColor = .white
            percentLabel.alignment = .center
            percentLabel.frame = NSRect(
                x: (size.width - progressWidth) / 2,
                y: progressY - 14,
                width: progressWidth,
                height: 12
            )
            percentLabel.drawsBackground = true
            percentLabel.backgroundColor = NSColor.black.withAlphaComponent(0.6)
            view.addSubview(percentLabel)
        }

        // Name (centered below icon)
        let nameField = NSTextField(wrappingLabelWithString: app.name)
        // Use full width minus small padding
        let nameWidth = size.width - 4
        let nameHeight: CGFloat = 32
        nameField.frame = NSRect(
            x: (size.width - nameWidth) / 2,
            y: -14,
            width: nameWidth,
            height: nameHeight
        )
        nameField.alignment = .center
        nameField.font = .systemFont(ofSize: 12)
        nameField.lineBreakMode = .byTruncatingTail
        nameField.maximumNumberOfLines = 2
        view.addSubview(nameField)

        // Only make clickable if not downloading
        if !isDownloading {
            let clickGesture = NSClickGestureRecognizer(target: self, action: #selector(gridItemClicked(_:)))
            view.addGestureRecognizer(clickGesture)
        }
        view.identifier = NSUserInterfaceItemIdentifier(app.path)

        return view
    }

    @objc private func gridItemClicked(_ gesture: NSClickGestureRecognizer) {
        guard let view = gesture.view,
              let path = view.identifier?.rawValue,
              let app = results.first(where: { $0.path == path }) else { return }
        executeItem(app)
    }

    // MARK: - Load Applications

    /// Monitor app directories for changes (new/uninstalled apps)
    private func setupAppDirectoryMonitoring() {
        // Monitor all top-level app directories
        let monitoredDirs = [
            "/Applications",
            "/System/Applications",
            NSHomeDirectory() + "/Applications"
        ]

        for dirPath in monitoredDirs {
            let fd = open(dirPath, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .delete, .rename],
                queue: DispatchQueue.global(qos: .utility)
            )

            source.setEventHandler { [weak self] in
                // Debounce: wait a moment for batch changes to complete
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.0) {
                    self?.loadApplications()
                }
            }

            source.setCancelHandler {
                Darwin.close(fd)
            }

            source.resume()
            appDirectoryMonitors.append(source)
        }
    }
    
    /// Monitor download progress for apps
    private func setupDownloadProgressMonitoring() {
        AppDownloadProgress.shared.setProgressCallback { [weak self] appPath, progress in
            DispatchQueue.main.async {
                guard let self = self, self.isVisible else { return }
                // Refresh the grid to show updated progress
                self.updateGridView()
            }
        }
    }

    private func loadApplications() {
        let fileManager = FileManager.default
        let appDirs = [
            "/Applications",
            "/Applications/Utilities",
            "/System/Applications",
            "/System/Applications/Utilities",
            // Xcode bundled tools (Icon Composer, Instruments, etc.)
            "/Applications/Xcode.app/Contents/Applications",
            NSHomeDirectory() + "/Applications"
        ]

        var items: [LaunchItem] = []
        var seenPaths = Set<String>()

        for dir in appDirs {
            scanDirectoryForApps(at: dir, fileManager: fileManager, items: &items, seenPaths: &seenPaths)
        }

        // Sync with install tracker (detects new/uninstalled apps)
        _ = AppInstallTracker.shared.syncWithApps(paths: items.map { $0.path })

        // Sort: new apps first, then alphabetically
        items.sort { a, b in
            let aIsNew = AppInstallTracker.shared.isNewlyInstalled(path: a.path)
            let bIsNew = AppInstallTracker.shared.isNewlyInstalled(path: b.path)
            if aIsNew != bIsNew { return aIsNew }
            return a.name.lowercased() < b.name.lowercased()
        }

        // Update on main thread
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.results = items
            self.filteredResults = items
            LauncherIndex.shared.update(apps: items.map { ($0.name, $0.path, nil) })

            // If launcher is visible, refresh the grid
            if self.isVisible {
                self.updateGridView()
            }
        }
    }

    private func scanDirectoryForApps(at path: String, fileManager: FileManager, items: inout [LaunchItem], seenPaths: inout Set<String>) {
        guard let contents = try? fileManager.contentsOfDirectory(atPath: path) else { return }

        for name in contents {
            // Skip hidden files and directories
            if name.hasPrefix(".") { continue }

            let fullPath = path + "/" + name

            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: fullPath, isDirectory: &isDir) else { continue }

            if isDir.boolValue {
                // If it's a .app bundle, add it
                if name.hasSuffix(".app") {
                    if !seenPaths.contains(fullPath) {
                        seenPaths.insert(fullPath)
                        let displayName = (name as NSString).deletingPathExtension
                        let category = readAppCategory(path: fullPath)
                        items.append(LaunchItem(name: displayName, path: fullPath, type: .application, category: category))
                    }
                } else {
                    // Recursively scan subdirectories
                    scanDirectoryForApps(at: fullPath, fileManager: fileManager, items: &items, seenPaths: &seenPaths)
                }
            }
        }
    }

    private func readAppCategory(path: String) -> String? {
        let plistPath = path + "/Contents/Info.plist"
        guard let data = FileManager.default.contents(atPath: plistPath),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let categoryType = plist["LSApplicationCategoryType"] as? String else {
            return nil
        }
        // Convert category type to display name
        return categoryDisplayName(for: categoryType)
    }

    private func categoryDisplayName(for categoryType: String) -> String {
        switch categoryType {
        case "public.app-category.utilities": return "Utilities"
        case "public.app-category.productivity": return "Productivity"
        case "public.app-category.games": return "Games"
        case "public.app-category.entertainment": return "Entertainment"
        case "public.app-category.education": return "Education"
        case "public.app-category.finance": return "Finance"
        case "public.app-category.lifestyle": return "Lifestyle"
        case "public.app-category.medical": return "Medical"
        case "public.app-category.music": return "Music"
        case "public.app-category.news": return "News"
        case "public.app-category.photography": return "Photography"
        case "public.app-category.social-networking": return "Social"
        case "public.app-category.travel": return "Travel"
        case "public.app-category.video": return "Video"
        case "public.app-category.weather": return "Weather"
        case "public.app-category.developer-tools": return "Developer Tools"
        case "public.app-category.graphics-design": return "Graphics & Design"
        case "public.app-category.business": return "Business"
        case "public.app-category.reference": return "Reference"
        case "public.app-category.sports": return "Sports"
        case "public.app-category.healthcare-fitness": return "Health & Fitness"
        default: return "Other"
        }
    }

}

// MARK: - NSSearchFieldDelegate

extension LauncherWindow: NSSearchFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        // Exit grid select mode when user starts typing
        if isGridSelectMode {
            isGridSelectMode = false
            updateGridSelectionHighlight()
        }
        filterResults(with: searchField.stringValue)
    }

    /// Handle keyboard shortcuts while search field is focused
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.cancelOperation(_:)):
            if isGridSelectMode {
                // Exit grid select mode
                isGridSelectMode = false
                updateGridSelectionHighlight()
                return true
            }
            hide()
            return true
        case #selector(NSResponder.moveUp(_:)):
            if isSearchMode {
                // In search mode, navigate results
                moveSelection(by: -1)
            } else if isGridSelectMode {
                // In grid select mode, move selection up
                moveGridSelection(rows: -1)
            } else {
                // In grid mode with empty search, enter select mode
                enterGridSelectMode()
            }
            return true
        case #selector(NSResponder.moveDown(_:)):
            if isSearchMode {
                // In search mode, navigate results
                moveSelection(by: 1)
            } else if isGridSelectMode {
                // In grid select mode, move selection down
                moveGridSelection(rows: 1)
            } else {
                // In grid mode with empty search, enter select mode
                enterGridSelectMode()
            }
            return true
        case #selector(NSResponder.moveLeft(_:)):
            if isGridSelectMode {
                moveGridSelection(columns: -1)
                return true
            } else if !isSearchMode {
                // Empty search - enter select mode
                enterGridSelectMode()
                return true
            }
            // Let system handle cursor movement in search field
            return false
        case #selector(NSResponder.moveRight(_:)):
            if isGridSelectMode {
                moveGridSelection(columns: 1)
                return true
            } else if !isSearchMode {
                // Empty search - enter select mode
                enterGridSelectMode()
                return true
            }
            // Let system handle cursor movement in search field
            return false
        case #selector(NSResponder.insertNewline(_:)):
            if isAutocompleteMode && !autocompleteSuggestions.isEmpty {
                // Confirm autocomplete
                saveToHistory()
                isAutocompleteMode = false
                autocompleteSuggestions = []
            } else if isSearchMode {
                // Execute selected item
                saveToHistory()
                executeSelected()
            } else if isGridSelectMode {
                // Execute grid selection
                executeGridSelection()
            }
            return true
        case #selector(NSResponder.insertTab(_:)):
            // Tab autocomplete
            performAutocomplete()
            return true
        default:
            // Let the system handle all other commands (copy, paste, cut, undo, redo, etc.)
            return false
        }
    }
}

// MARK: - NSTableViewDataSource / Delegate

extension LauncherWindow: NSTableViewDataSource, NSTableViewDelegate {

    func numberOfRows(in tableView: NSTableView) -> Int {
        return filteredResults.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = filteredResults[row]

        let cell = NSTableCellView()
        cell.identifier = NSUserInterfaceItemIdentifier("cell")

        // Icon
        let imageView = NSImageView(frame: NSRect(x: 8, y: 8, width: 32, height: 32))
        imageView.image = item.icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        cell.addSubview(imageView)

        // Title
        let titleField = NSTextField(frame: NSRect(x: 48, y: 26, width: tableView.bounds.width - 64, height: 18))
        titleField.stringValue = item.name
        titleField.isEditable = false
        titleField.isBordered = false
        titleField.drawsBackground = false
        titleField.font = .systemFont(ofSize: 14, weight: .medium)
        cell.addSubview(titleField)

        // Subtitle
        if !item.path.isEmpty && item.type == .command {
            let subtitleField = NSTextField(frame: NSRect(x: 48, y: 6, width: tableView.bounds.width - 64, height: 18))
            subtitleField.stringValue = item.path
            subtitleField.isEditable = false
            subtitleField.isBordered = false
            subtitleField.drawsBackground = false
            subtitleField.font = .systemFont(ofSize: 12)
            subtitleField.textColor = .secondaryLabelColor
            subtitleField.lineBreakMode = .byTruncatingTail
            cell.addSubview(subtitleField)
        }

        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updatePreview()
    }
}

// MARK: - Keyboard Handling

extension LauncherWindow {
    override func keyDown(with event: NSEvent) {
        let chars = event.characters?.lowercased() ?? ""

        switch event.keyCode {
        case 53: // Esc
            if isGridSelectMode {
                // Exit grid select mode
                isGridSelectMode = false
                updateGridSelectionHighlight()
            } else {
                hide()
            }

        case 36, 76: // Enter / Return
            if isSearchMode {
                if event.modifierFlags.contains(.command) {
                    showSelectedInFinder()
                } else {
                    executeSelected()
                }
            } else if isGridSelectMode {
                executeGridSelection()
            }

        case 125: // Down arrow
            if isSearchMode {
                moveSelection(by: 1)
            } else if isGridSelectMode {
                moveGridSelection(rows: 1)
            } else {
                // Only up/down arrows can enter grid select mode
                enterGridSelectMode()
            }

        case 126: // Up arrow
            if isSearchMode {
                moveSelection(by: -1)
            } else if isGridSelectMode {
                moveGridSelection(rows: -1)
            } else {
                // Empty search - enter select mode
                enterGridSelectMode()
            }

        case 123: // Left arrow
            if isGridSelectMode {
                moveGridSelection(columns: -1)
            } else if !isSearchMode {
                // Empty search - enter select mode
                enterGridSelectMode()
            }

        case 124: // Right arrow
            if isGridSelectMode {
                moveGridSelection(columns: 1)
            } else if !isSearchMode {
                // Empty search - enter select mode
                enterGridSelectMode()
            }

        // WASD (gaming direction keys) - only work when already in grid select mode
        case 13: // W - up
            if isGridSelectMode && chars == "w" {
                moveGridSelection(rows: -1)
            }
        case 1: // S - down
            if isGridSelectMode && chars == "s" {
                moveGridSelection(rows: 1)
            }
        case 0: // A - left
            if isGridSelectMode && chars == "a" {
                moveGridSelection(columns: -1)
            }
        case 2: // D - right
            if isGridSelectMode && chars == "d" {
                moveGridSelection(columns: 1)
            }

        // HJKL (vim direction keys) - only work when already in grid select mode
        case 4: // H - left
            if isGridSelectMode && chars == "h" {
                moveGridSelection(columns: -1)
            }
        case 38: // J - down
            if isGridSelectMode && chars == "j" {
                moveGridSelection(rows: 1)
            }
        case 40: // K - up
            if isGridSelectMode && chars == "k" {
                moveGridSelection(rows: -1)
            }
        case 37: // L - right
            if isGridSelectMode && chars == "l" {
                moveGridSelection(columns: 1)
            }

        default:
            super.keyDown(with: event)
        }
    }

    /// Enter grid selection mode
    private func enterGridSelectMode() {
        guard !isSearchMode else { return }
        isGridSelectMode = true
        selectedGridIndex = 0
        updateGridSelectionHighlight()
        // No need to scroll on first entry - grid starts at top
    }

    /// Move grid selection by rows or columns
    private func moveGridSelection(rows: Int = 0, columns: Int = 0) {
        guard isGridSelectMode, !gridAppItems.isEmpty else { return }

        let itemWidth: CGFloat = 95
        let spacing: CGFloat = 10
        let columnsPerPage = Int(gridView.bounds.width / (itemWidth + spacing))

        let currentRow = selectedGridIndex / columnsPerPage
        let currentCol = selectedGridIndex % columnsPerPage

        var newRow = currentRow + rows
        var newCol = currentCol + columns

        // Clamp to valid range
        let totalItems = gridAppItems.count
        let totalRows = (totalItems + columnsPerPage - 1) / columnsPerPage

        newRow = max(0, min(totalRows - 1, newRow))
        newCol = max(0, min(columnsPerPage - 1, newCol))

        let newIndex = newRow * columnsPerPage + newCol
        selectedGridIndex = min(newIndex, totalItems - 1)

        updateGridSelectionHighlight()
        scrollToGridSelection()
    }

    /// Scroll to make selected item visible
    private func scrollToGridSelection() {
        guard isGridSelectMode else { return }

        let itemWidth: CGFloat = 95
        let itemHeight: CGFloat = 95
        let spacing: CGFloat = 10
        let columns = Int(gridView.bounds.width / (itemWidth + spacing))

        let row = selectedGridIndex / columns
        let itemY = CGFloat(row) * (itemHeight + spacing) + 10

        // Get visible rect
        let visibleRect = gridScrollView.contentView.bounds

        // Only scroll if item is outside visible area
        let itemBottom = itemY
        let itemTop = itemY + itemHeight
        let visibleBottom = visibleRect.origin.y
        let visibleTop = visibleRect.origin.y + visibleRect.height

        if itemBottom < visibleBottom || itemTop > visibleTop {
            // Item is not fully visible, scroll to it
            gridScrollView.contentView.scroll(to: NSPoint(x: 0, y: itemY - 20))
        }
    }

    /// Execute the selected grid item
    private func executeGridSelection() {
        guard isGridSelectMode, selectedGridIndex < gridAppItems.count else { return }
        let item = gridAppItems[selectedGridIndex]
        executeItem(item)
    }

    private func moveSelection(by offset: Int) {
        guard isSearchMode, !filteredResults.isEmpty else { return }
        let current = tableView.selectedRow
        let next = max(0, min(filteredResults.count - 1, current + offset))
        tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        tableView.scrollRowToVisible(next)
    }

    private func showSelectedInFinder() {
        guard isSearchMode, !filteredResults.isEmpty else { return }
        var row = tableView.selectedRow
        if row < 0 { row = 0 }
        guard row < filteredResults.count else { return }
        let item = filteredResults[row]
        hide()
        item.showInFinder()
    }
}

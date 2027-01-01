// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import Carbon

/// A flipped NSView where Y=0 is at the top (for scroll views to start at top)
private class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// A focusable button that can accept keyboard focus
private class FocusableButton: NSControl {
    private var label: NSTextField!

    var title: String = "" {
        didSet {
            label?.stringValue = title
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.borderWidth = 0
        updateBackgroundColor()

        label = NSTextField(frame: bounds)
        label.isBezeled = false
        label.drawsBackground = false
        label.isEditable = false
        label.isSelectable = false
        label.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        label.textColor = NSColor.textColor
        label.alignment = .center
        label.autoresizingMask = [.width, .height]
        label.cell?.wraps = false
        label.cell?.isScrollable = true
        addSubview(label)
    }

    private func updateBackgroundColor() {
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        }
    }

    override func layout() {
        super.layout()
        let font = label.font ?? NSFont.systemFont(ofSize: 12, weight: .medium)
        let textSize = (title as NSString).size(withAttributes: [.font: font])
        let textHeight = textSize.height
        let yOffset = (bounds.height - textHeight) / 2
        label.frame = NSRect(x: 0, y: yOffset, width: bounds.width, height: textHeight)
    }

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.2).cgColor
        }
        return result
    }

    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        if result {
            updateBackgroundColor()
        }
        return result
    }

    override func mouseDown(with event: NSEvent) {
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
    }

    override func mouseUp(with event: NSEvent) {
        updateBackgroundColor()
        sendAction(action, to: target)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 { // Enter key
            sendAction(action, to: target)
        } else if event.keyCode == 48 { // Tab key
            super.keyDown(with: event)
        } else {
            super.keyDown(with: event)
        }
    }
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

/// Custom text field that can intercept Tab key for navigation
private class LauncherTextField: NSTextField {
    weak var launcherWindow: LauncherWindow?
}

/// A borderless, centered, floating window that hosts the launcher UI.
/// Hides automatically when it loses focus.
final class LauncherWindow: NSWindow {

    private var container: NSVisualEffectView!
    private var searchField: NSTextField!  // Text field for search input
    private var searchFieldContainer: NSView!  // Container that looks like search field
    private var searchIconView: NSImageView!
    private var tokenContainer: NSView!  // Container for token inside search field
    private var tableView: NSTableView!
    private var scrollView: NSScrollView!
    private var previewScrollView: NSScrollView!
    private var previewTextView: NSTextView!
    private var gridView: FlippedView!
    private var gridScrollView: NSScrollView!
    private var categoryScrollView: NSScrollView!
    private var categoryButtonsContainer: NSView!
    private var categoryTokenView: NSView?
    private var isSearchMode = false
    private var selectedCategory: String? = nil
    private var categoryApps: [LaunchItem] = []  // Apps in the selected category for local filtering

    /// Grid selection mode (when no search input, arrow keys enter this mode)
    private var isGridSelectMode = false
    private var selectedGridIndex: Int = 0
    private var gridAppItems: [LaunchItem] = []  // Apps currently displayed in grid
    private var gridItemViews: [NSView] = []  // Grid item views for highlighting
    private var categoryButtonFocusIndex: Int = -1  // -1 means no focus on category buttons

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

        // Disable automatic key view loop so Tab key reaches sendEvent
        autorecalculatesKeyViewLoop = false

        setupUI()

        // Listen for app appearance changes (when user changes theme in settings)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appAppearanceChanged),
            name: NSNotification.Name("NSAppearanceChangedNotification"),
            object: nil
        )

        // Listen for system appearance changes (when macOS theme changes)
        DistributedNotificationCenter.default.addObserver(
            self,
            selector: #selector(systemAppearanceChanged),
            name: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil
        )

        // Listen for language changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageChanged),
            name: .languageChanged,
            object: nil
        )

        // Set initial colors
        updateAppearanceColors()

        // Monitor app directories for changes (new/uninstalled apps)
        setupAppDirectoryMonitoring()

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

            // Tab - navigate category buttons
            if event.keyCode == 48 {
                self.handleTabKey(shift: event.modifierFlags.contains(.shift))
                return nil
            }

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

        // Search field container (looks like search field, holds token + text field)
        searchFieldContainer = NSView(frame: NSRect(
            x: 20,
            y: viewHeight - 56,
            width: viewWidth - 68,
            height: 40
        ))
        searchFieldContainer.autoresizingMask = [.maxYMargin, .width]
        searchFieldContainer.wantsLayer = true
        searchFieldContainer.layer?.cornerRadius = 10
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            searchFieldContainer.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
        }
        container.addSubview(searchFieldContainer)

        // Token container (inside search field, for category token)
        tokenContainer = NSView(frame: NSRect(x: 8, y: 6, width: 0, height: 28))
        tokenContainer.wantsLayer = true
        tokenContainer.layer?.cornerRadius = 6
        searchFieldContainer.addSubview(tokenContainer)
        
        // Search text field (plain text field, vertically centered)
        let searchFont = NSFont.systemFont(ofSize: 18)
        let searchTextHeight = "Search".size(withAttributes: [.font: searchFont]).height
        let containerHeight: CGFloat = 40
        let searchY = (containerHeight - searchTextHeight) / 2
        
        searchField = LauncherTextField(frame: NSRect(
            x: 8,
            y: searchY,
            width: searchFieldContainer.bounds.width - 16,
            height: searchTextHeight
        ))
        (searchField as? LauncherTextField)?.launcherWindow = self
        searchField.autoresizingMask = [.width]
        searchField.font = searchFont
        searchField.focusRingType = .none
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searchFieldChanged)
        searchField.isBezeled = false
        searchField.drawsBackground = false
        searchField.isEditable = true
        searchField.placeholderString = L("launcher.search.placeholder")
        searchField.textColor = NSColor.textColor
        searchField.alignment = .left
        searchField.cell?.wraps = false
        searchField.cell?.isScrollable = true
        searchFieldContainer.addSubview(searchField)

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

        // Category buttons row (below search field)
        setupCategoryButtons(container: container, viewWidth: viewWidth, viewHeight: viewHeight)

        // Grid view (default view) - creates gridScrollView first
        setupGridView(container: container, viewWidth: viewWidth, viewHeight: viewHeight)

        // List view (search results)
        setupListView(container: container, viewWidth: viewWidth, viewHeight: viewHeight)

        // Preview panel (right side) - hidden by default, shown in search mode
        let categoryRowHeight: CGFloat = 34
        previewScrollView = NSScrollView(frame: NSRect(
            x: 500,
            y: 16,
            width: viewWidth - 516,
            height: viewHeight - 80 - categoryRowHeight
        ))
        previewScrollView.autoresizingMask = [.width, .height]
        previewScrollView.hasVerticalScroller = true
        previewScrollView.drawsBackground = false
        previewScrollView.borderType = .noBorder
        previewScrollView.isHidden = true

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

    private func setupCategoryButtons(container: NSView, viewWidth: CGFloat, viewHeight: CGFloat) {
        // Category buttons row: button height + 4px padding
        let buttonHeight: CGFloat = 30
        let rowHeight: CGFloat = buttonHeight + 4  // 34, with 2px top and bottom padding

        // Scroll view for category buttons (horizontal scroll only, no scrollbar)
        // x=28 to align with search field (searchFieldContainer.x=20 + searchField.x=8)
        categoryScrollView = NSScrollView(frame: NSRect(
            x: 28,
            y: viewHeight - 56 - rowHeight - 4,
            width: viewWidth - 44,
            height: rowHeight
        ))
        categoryScrollView.hasHorizontalScroller = false
        categoryScrollView.hasVerticalScroller = false
        categoryScrollView.drawsBackground = false
        categoryScrollView.borderType = .noBorder
        categoryScrollView.autoresizingMask = [.width, .minYMargin]
        
        // Disable vertical scrolling and elasticity
        categoryScrollView.verticalScrollElasticity = .none
        categoryScrollView.horizontalScrollElasticity = .allowed
        
        // Remove default content insets from clip view
        let clipView = categoryScrollView.contentView
        clipView.drawsBackground = false
        clipView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        
        // Container for buttons (exact height)
        categoryButtonsContainer = NSView(frame: NSRect(x: 0, y: 0, width: viewWidth - 32, height: rowHeight))
        categoryScrollView.documentView = categoryButtonsContainer
        
        container.addSubview(categoryScrollView)
    }
    
    private func updateCategoryButtons() {
        // Clear existing buttons
        for subview in categoryButtonsContainer.subviews {
            subview.removeFromSuperview()
        }
        
        // Collect unique categories from apps
        var categories = Set<String>()
        for app in results {
            if let category = app.category {
                categories.insert(category)
            }
        }
        
        // Sort categories alphabetically
        let sortedCategories = categories.sorted()
        
        // Layout constants
        let buttonHeight: CGFloat = 30
        let buttonSpacing: CGFloat = 3  // 3px spacing between buttons
        let verticalPadding: CGFloat = 2  // 2px vertical padding

        var xOffset: CGFloat = 0  // First button starts at 0, aligned with search field (scrollView.x accounts for offset)
        
        // Add category buttons
        for (index, category) in sortedCategories.enumerated() {
            let button = createCategoryButton(title: category)
            button.tag = index
            button.target = self
            button.action = #selector(categoryButtonClicked(_:))
            // Calculate button width based on title
            let titleSize = (category as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)])
            let buttonWidth = titleSize.width + 16
            button.frame = NSRect(x: xOffset, y: verticalPadding, width: buttonWidth, height: buttonHeight)
            categoryButtonsContainer.addSubview(button)
            xOffset = button.frame.maxX + buttonSpacing
        }
        
        // Update container width only (height stays fixed)
        let currentHeight = categoryButtonsContainer.frame.height
        categoryButtonsContainer.frame = NSRect(x: 0, y: 0, width: max(xOffset, categoryScrollView.bounds.width), height: currentHeight)
    }
    
    private func createCategoryButton(title: String) -> FocusableButton {
        let button = FocusableButton()
        button.title = title
        button.target = self
        button.action = #selector(categoryButtonClicked(_:))
        return button
    }
    
    @objc private func categoryButtonClicked(_ sender: FocusableButton) {
        // Highlight the selected button
        for case let button as FocusableButton in categoryButtonsContainer.subviews {
            if button.tag == sender.tag {
                button.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
                button.layer?.borderWidth = 1
                button.layer?.borderColor = NSColor.controlAccentColor.cgColor
            } else {
                NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
                    button.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
                }
                button.layer?.borderWidth = 0
            }
        }

        // Set selected category and enter filter mode
        selectedCategory = sender.title
        showCategoryToken(category: sender.title)
        // Enter filter mode - get apps in this category for local filtering
        categoryApps = results.filter { $0.category == sender.title }
        // Show all apps in this category (instant, no search)
        filterCategoryApps(query: searchField.stringValue)

        // Return focus to search field
        makeFirstResponder(searchField)
    }
    
    private func showCategoryToken(category: String) {
        // Remove existing token
        removeCategoryToken()
        
        // Token dimensions
        let tokenHeight: CGFloat = 28
        let labelFont = NSFont.systemFont(ofSize: 13, weight: .medium)
        let closeSize: CGFloat = 14
        let hPadding: CGFloat = 6
        
        // Calculate token width
        let labelText = category
        let labelTextSize = (labelText as NSString).size(withAttributes: [.font: labelFont])
        let tokenWidth = hPadding + labelTextSize.width + 4 + closeSize + hPadding
        
        // Token container - the "jelly block" inside search field, at left edge
        tokenContainer.frame = NSRect(x: 8, y: 6, width: tokenWidth, height: tokenHeight)
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            tokenContainer.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        }
        tokenContainer.layer?.borderWidth = 0
        
        // Add label (vertically centered)
        let labelHeight = labelTextSize.height
        let label = NSTextField(frame: NSRect(x: hPadding, y: (tokenHeight - labelHeight) / 2, width: labelTextSize.width + 4, height: labelHeight))
        label.stringValue = category
        label.isBezeled = false
        label.drawsBackground = false
        label.isEditable = false
        label.font = labelFont
        label.textColor = NSColor.textColor
        label.alignment = .left
        label.isSelectable = false
        tokenContainer.addSubview(label)
        
        // Add close button (vertically centered)
        let closeButton = NSButton(frame: NSRect(x: tokenWidth - hPadding - closeSize, y: (tokenHeight - closeSize) / 2, width: closeSize, height: closeSize))
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Remove")
        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.contentTintColor = NSColor.secondaryLabelColor
        closeButton.target = self
        closeButton.action = #selector(removeTokenClicked)
        tokenContainer.addSubview(closeButton)
        
        categoryTokenView = tokenContainer
        
        // Move search text field right to make room for token
        let searchFieldStartX = 8 + tokenWidth + 4
        var searchFrame = searchField.frame
        searchFrame.origin.x = searchFieldStartX
        searchFrame.size.width = searchFieldContainer.bounds.width - searchFieldStartX - 8
        searchField.frame = searchFrame
    }
    
    private func removeCategoryToken() {
        // Clear token container
        for subview in tokenContainer.subviews {
            subview.removeFromSuperview()
        }
        tokenContainer.frame = NSRect(x: 8, y: 6, width: 0, height: 28)
        tokenContainer.layer?.backgroundColor = NSColor.clear.cgColor
        categoryTokenView = nil
        
        // Reset search field position
        var searchFrame = searchField.frame
        searchFrame.origin.x = 8
        searchFrame.size.width = searchFieldContainer.bounds.width - 16
        searchField.frame = searchFrame
    }
    
    @objc private func removeTokenClicked() {
        selectedCategory = nil
        categoryApps = []
        categoryButtonFocusIndex = -1  // Reset button focus
        removeCategoryToken()

        // Reset button states
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            for case let button as FocusableButton in categoryButtonsContainer.subviews {
                button.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
                button.layer?.borderWidth = 0
            }
        }

        // Return to default launcher state
        isSearchMode = false
        gridScrollView.isHidden = false
        scrollView.isHidden = true
        previewScrollView.isHidden = true
        updateGridView()
    }

    /// Navigate between category buttons with Tab/Shift+Tab
    private func navigateCategoryButtons(forward: Bool) {
        let buttons = categoryButtonsContainer.subviews.compactMap { $0 as? FocusableButton }.sorted { $0.frame.origin.x < $1.frame.origin.x }

        guard !buttons.isEmpty else { return }

        if forward {
            categoryButtonFocusIndex += 1
            if categoryButtonFocusIndex >= buttons.count {
                categoryButtonFocusIndex = 0
            }
        } else {
            categoryButtonFocusIndex -= 1
            if categoryButtonFocusIndex < 0 {
                categoryButtonFocusIndex = buttons.count - 1
            }
        }

        // Transfer focus to the selected button
        let button = buttons[categoryButtonFocusIndex]
        _ = NSApp.keyWindow?.makeFirstResponder(button) ?? false

        // Scroll to make the button visible
        let buttonFrame = button.frame
        let scrollViewWidth = categoryScrollView.bounds.width
        let currentOffset = categoryScrollView.contentView.bounds.origin.x

        // Calculate if button is visible
        let buttonLeft = buttonFrame.origin.x
        let buttonRight = buttonFrame.origin.x + buttonFrame.width

        // If button is to the left of visible area
        if buttonLeft < currentOffset {
            categoryScrollView.contentView.scroll(to: NSPoint(x: buttonLeft, y: 0))
        }
        // If button is to the right of visible area
        else if buttonRight > currentOffset + scrollViewWidth {
            let newOffset = buttonRight - scrollViewWidth
            categoryScrollView.contentView.scroll(to: NSPoint(x: newOffset, y: 0))
        }
    }

    /// Activate the focused category button with Enter
    private func activateFocusedCategoryButton() {
        let buttons = categoryButtonsContainer.subviews.compactMap { $0 as? FocusableButton }.sorted { $0.frame.origin.x < $1.frame.origin.x }

        guard categoryButtonFocusIndex >= 0 && categoryButtonFocusIndex < buttons.count else { return }

        let button = buttons[categoryButtonFocusIndex]
        categoryButtonClicked(button)
        categoryButtonFocusIndex = -1  // Reset focus
        
        // Return focus to search field
        makeFirstResponder(searchField)
    }

    private func setupGridView(container: NSView, viewWidth: CGFloat, viewHeight: CGFloat) {
        // Category buttons row height (must match setupCategoryButtons)
        let categoryRowHeight: CGFloat = 34
        gridScrollView = NSScrollView(frame: NSRect(
            x: 16,
            y: 16,
            width: viewWidth - 32,
            height: viewHeight - 80 - categoryRowHeight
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
        // Category buttons row height (must match setupCategoryButtons)
        let categoryRowHeight: CGFloat = 34
        scrollView = NSScrollView(frame: NSRect(
            x: 16,
            y: 16,
            width: viewWidth - 320,
            height: viewHeight - 80 - categoryRowHeight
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

        // Reset search and view states BEFORE showing window
        searchField.stringValue = ""
        isSearchMode = false
        isGridSelectMode = false
        selectedGridIndex = 0
        gridScrollView.isHidden = false
        scrollView.isHidden = true
        previewScrollView.isHidden = true
        previewTextView.string = ""

        // Reset autocomplete and history
        isAutocompleteMode = false
        autocompleteSuggestions = []
        historyIndex = -1
        currentInput = ""

        // Update grid view with current data (may be empty if still loading)
        updateGridView()

        // Center on the screen with mouse cursor (multi-monitor support)
        centerOnMouseScreen()

        // Now show the window - all states are already set correctly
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
        // Reset button focus index
        categoryButtonFocusIndex = -1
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

    /// Update colors based on current appearance (dark/light mode)
    private func updateAppearanceColors() {
        // Get colors in the context of app's effective appearance
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            searchFieldContainer.layer?.backgroundColor = NSColor.textBackgroundColor.cgColor

            for case let button as FocusableButton in categoryButtonsContainer.subviews {
                button.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
            }
        }
    }

    @objc private func appAppearanceChanged() {
        updateAppearanceColors()
    }

    @objc private func systemAppearanceChanged() {
        // System theme changed - update colors if app theme is set to "system"
        let appTheme = UserDefaults.standard.string(forKey: "app.theme") ?? "system"
        if appTheme == "system" {
            // Small delay to let the system appearance propagate
            DispatchQueue.main.async {
                self.updateAppearanceColors()
            }
        }
    }

    @objc private func languageChanged() {
        searchField.placeholderString = L("launcher.search.placeholder")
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
        
        // Clear token state when window loses focus
        if selectedCategory != nil {
            selectedCategory = nil
            categoryApps = []
            categoryButtonFocusIndex = -1  // Reset button focus
            removeCategoryToken()
            // Reset button states
            NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
                for case let button as FocusableButton in categoryButtonsContainer.subviews {
                    button.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
                    button.layer?.borderWidth = 0
                }
            }
            // Reset to default mode
            isSearchMode = false
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // Intercept all events at window level
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.keyCode == 48 { // Tab key
            // Ignore caps lock when checking for shift
            let isShift = event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.shift)
            handleTabKey(shift: isShift)
            return
        }
        super.sendEvent(event)
    }

    // MARK: - Logging

    private func log(_ message: String) {
        guard LogSettings.shared.launcherLogEnabled else { return }
        LogSettings.write("[Launcher] \(message)", to: LogSettings.shared.launcherLogPath)
    }

    /// Handle Tab key from custom text field
    func handleTabKey(shift: Bool) {
        if !isSearchMode && selectedCategory == nil {
            navigateCategoryButtons(forward: !shift)
        } else {
            performAutocomplete()
        }
    }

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

        // If in filter mode (category selected), do local filtering on category apps
        if selectedCategory != nil {
            // No debounce for local filtering - instant response
            filterCategoryApps(query: query)
            return
        }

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

    /// Filter apps within the selected category (local, instant)
    private func filterCategoryApps(query: String) {
        guard let _ = selectedCategory else { return }

        let filtered: [LaunchItem]
        if query.isEmpty {
            // Show all apps in this category
            filtered = categoryApps
        } else {
            // Filter by name using fuzzy match
            let queryLower = query.lowercased()
            filtered = categoryApps.filter { app in
                let nameLower = app.name.lowercased()
                // Simple contains match for instant filtering
                if nameLower.contains(queryLower) {
                    return true
                }
                // Also try pinyin for Chinese app names
                let pinyin = PinyinConverter.shared.fullPinyin(app.name).lowercased()
                return pinyin.contains(queryLower)
            }
        }

        isSearchMode = true
        gridScrollView.isHidden = false
        scrollView.isHidden = true
        previewScrollView.isHidden = true
        filteredResults = filtered
        updateGridView()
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
            
            // Apply category filter if selected
            if let category = self.selectedCategory {
                appResults = appResults.filter { $0.category == category }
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
        if query.isEmpty && selectedCategory == nil {
            isSearchMode = false
            gridScrollView.isHidden = false
            scrollView.isHidden = true
            previewScrollView.isHidden = true
            updateGridView()
            previewTextView.string = ""
            return
        }

        // If there's a selected category (token), show grid instead of list
        if selectedCategory != nil {
            isSearchMode = true
            gridScrollView.isHidden = false
            scrollView.isHidden = true
            previewScrollView.isHidden = true
            
            filteredResults = merged
            updateGridView()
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
        hide()
        DispatchQueue.global(qos: .utility).async {
            if item.type == .application {
                LaunchHistory.shared.record(identifier: item.path)
            }
        }
        item.execute()
    }

    @objc private func previewDoubleClicked() {
        // Double-click on preview executes the selected item's action
        let row = tableView.selectedRow
        guard row >= 0 && row < filteredResults.count else { return }
        let item = filteredResults[row]
        hide()
        DispatchQueue.global(qos: .utility).async {
            if item.type == .application {
                LaunchHistory.shared.record(identifier: item.path)
            }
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
            if item.type == .application {
                LaunchHistory.shared.record(identifier: item.path)
            }
            LaunchHistory.shared.normalizeScores()
            DispatchQueue.main.async {
                item.execute()
            }
        }
    }

    private func executeItem(_ item: LaunchItem) {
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
            if item.type == .application {
                LaunchHistory.shared.record(identifier: item.path)
            }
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

        // Determine which apps to display
        let displayApps: [LaunchItem]
        if isSearchMode {
            // In search/filter mode, use filteredResults directly (already filtered)
            displayApps = filteredResults
        } else {
            // Default mode: show all apps, filter hidden
            displayApps = results.filter { !HiddenAppsManager.shared.isHidden(path: $0.path) }
        }

        // Utilities paths
        let utilitiesPaths = [
            "/Applications/Utilities",
            "/System/Applications/Utilities",
            "/System/Library/CoreServices/Applications"
        ]

        // Helper to check if app is in Utilities
        func isUtilitiesApp(_ app: LaunchItem) -> Bool {
            for path in utilitiesPaths {
                if app.path.hasPrefix(path) {
                    return true
                }
            }
            return false
        }

        // Helper to sort apps by frequency
        func sortByFrequency(_ apps: [LaunchItem]) -> [LaunchItem] {
            return apps.sorted { a, b in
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
        }

        // Split into two groups and sort each independently
        let commonApps = sortByFrequency(displayApps.filter { !isUtilitiesApp($0) })
        let utilitiesApps = sortByFrequency(displayApps.filter { isUtilitiesApp($0) })

        // Build grouped array
        let groupedApps: [(String, [LaunchItem])] = [("", commonApps)] + (utilitiesApps.isEmpty ? [] : [("Utilities", utilitiesApps)])

        // Collect all apps for grid selection
        gridAppItems = groupedApps.flatMap { $0.1 }

        // Calculate total height needed
        var totalHeight: CGFloat = 0 // no top padding
        for (_, apps) in groupedApps {
            if !apps.isEmpty && groupedApps.count > 1 && groupedApps.first?.0 != "" {
                totalHeight += groupHeaderHeight
            }
            let rows = Int(ceil(Double(apps.count) / Double(columns)))
            totalHeight += CGFloat(rows) * (itemHeight + spacing)
        }
        totalHeight += 10 // bottom padding

        // Set grid view frame
        let contentHeight = max(gridScrollView.bounds.height, totalHeight)
        gridView.frame = NSRect(x: 0, y: 0, width: gridScrollView.bounds.width, height: contentHeight)

        // Start placing items from top (y=0 with flipped coordinates)
        var y: CGFloat = 0
        var x: CGFloat = 10
        var globalIndex = 0

        // Clear and rebuild grid item views
        gridItemViews = []

        for (groupName, apps) in groupedApps {
            // Group header - show separator line with label for "Utilities" group
            if groupName == "Utilities" && !apps.isEmpty {
                let separatorY = y + 8
                let lineWidth = gridView.bounds.width - 20

                // "Utilities" label
                let utilitiesLabel = NSTextField(labelWithString: "Utilities")
                utilitiesLabel.frame = NSRect(x: 10, y: y, width: 70, height: 16)
                utilitiesLabel.font = .systemFont(ofSize: 12, weight: .medium)
                utilitiesLabel.textColor = .secondaryLabelColor
                gridView.addSubview(utilitiesLabel)

                // Horizontal line (right of label)
                let lineStartX: CGFloat = 68
                let lineView = NSView(frame: NSRect(x: lineStartX, y: separatorY + 6, width: lineWidth - lineStartX + 10, height: 1))
                lineView.wantsLayer = true
                lineView.layer?.backgroundColor = NSColor.separatorColor.cgColor
                gridView.addSubview(lineView)

                y += groupHeaderHeight + 4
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

        // Selection highlight background
        if isSelected {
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
        view.addSubview(imageView)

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
        nameField.isSelectable = false  // Make text non-selectable so clicks go to parent view
        view.addSubview(nameField)

        let clickGesture = NSClickGestureRecognizer(target: self, action: #selector(gridItemClicked(_:)))
        view.addGestureRecognizer(clickGesture)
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

    private func loadApplications() {
        let fileManager = FileManager.default
        let appDirs = [
            "/Applications",
            "/Applications/Utilities",
            "/System/Applications",
            "/System/Applications/Utilities",
            "/System/Library/CoreServices/Applications",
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

            // Update category buttons
            self.updateCategoryButtons()

            // If launcher is visible, refresh the grid
            if self.isVisible {
                self.updateGridView()
            }
        }
    }

    /// Check if macOS is running a beta/seed build (has SeedProgram.plist)
    private static var isBetaMacOS: Bool = {
        FileManager.default.fileExists(atPath: "/System/Library/CoreServices/SeedProgram.plist")
    }()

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
                    // Skip Feedback Assistant on non-beta macOS
                    let displayName = (name as NSString).deletingPathExtension
                    if displayName == "Feedback Assistant" && !Self.isBetaMacOS {
                        continue
                    }

                    if !seenPaths.contains(fullPath) {
                        seenPaths.insert(fullPath)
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
            // Enter: activate focused category button or execute selection
            if categoryButtonFocusIndex >= 0 {
                // Activate focused category button
                activateFocusedCategoryButton()
                return true
            }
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
            // Tab: navigate category buttons or autocomplete
            if !isSearchMode && selectedCategory == nil {
                // Navigate category buttons directly
                let isShift = NSEvent.modifierFlags.contains(.shift)
                navigateCategoryButtons(forward: !isShift)
                return true
            }
            // Tab autocomplete in search mode
            performAutocomplete()
            return true
        case #selector(NSResponder.deleteBackward(_:)):
            // Backspace: if search field is empty and token exists, remove token
            if searchField.stringValue.isEmpty && selectedCategory != nil {
                selectedCategory = nil
                categoryApps = []
                categoryButtonFocusIndex = -1  // Reset button focus
                removeCategoryToken()
                // Reset button states
                NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
                    for case let button as FocusableButton in categoryButtonsContainer.subviews {
                        button.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
                        button.layer?.borderWidth = 0
                    }
                }
                // Return to default launcher state
                isSearchMode = false
                gridScrollView.isHidden = false
                scrollView.isHidden = true
                previewScrollView.isHidden = true
                updateGridView()
                return true
            }
            return false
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

        case 48: // Tab
            // Navigate category buttons in default mode
            if !isSearchMode && selectedCategory == nil {
                let isShift = event.modifierFlags.contains(.shift)
                navigateCategoryButtons(forward: !isShift)
            } else {
                super.keyDown(with: event)
            }

        case 51: // Delete/Backspace
            // If search field is empty and category token exists, remove token and return to default state
            if searchField.stringValue.isEmpty && selectedCategory != nil {
                selectedCategory = nil
                categoryApps = []
                categoryButtonFocusIndex = -1  // Reset button focus
                removeCategoryToken()
                // Reset button states
                NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
                    for case let button as FocusableButton in categoryButtonsContainer.subviews {
                        button.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
                        button.layer?.borderWidth = 0
                    }
                }
                // Return to default launcher state
                isSearchMode = false
                gridScrollView.isHidden = false
                scrollView.isHidden = true
                previewScrollView.isHidden = true
                updateGridView()
            } else {
                super.keyDown(with: event)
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

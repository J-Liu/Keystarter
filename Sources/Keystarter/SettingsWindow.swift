// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import Carbon
import KeystarterCore
import UniformTypeIdentifiers

/// A view that clears first responder when clicked.
private class ClickableView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(nil)
        super.mouseDown(with: event)
    }
}

/// Settings window with tabs for configuration.
final class SettingsWindow: NSWindow, NSTabViewDelegate, NSTextFieldDelegate {

    private var tabView: NSTabView!
    private var generalTab: NSView!
    private var monitorTab: NSView!
    private var clipboardTab: NSView!
    private var readlaterTab: NSView!
    private var notesTab: NSView!
    private var advancedTab: NSView!
    private var aboutTab: NSView!
    private var hotkeyRecorder: HotkeyRecorderButton!
    private var clipboardHotkeyRecorder: HotkeyRecorderButton!
    private var readlaterHotkeyRecorder: HotkeyRecorderButton!
    private var notesHotkeyRecorder: HotkeyRecorderButton!
    private var windowSwitcherCheckbox: NSButton!
    private var loginCheckbox: NSButton!
    private var monitorEnabledCheckbox: NSButton!
    private var clipboardEnabledCheckbox: NSButton!
    private var notesEnabledCheckbox: NSButton!
    private var notesFontButton: NSButton!
    private var notesLightColorWell: NSColorWell!
    private var notesDarkColorWell: NSColorWell!
    private var maxCountField: NSTextField!
    private var maxDaysField: NSTextField!
    private var opacityValueLabel: NSTextField!
    private var cornerRadiusValueLabel: NSTextField!
    private var iconBrightnessValueLabel: NSTextField!
    private var iconSaturationValueLabel: NSTextField!
    private var darkModeIconCheckbox: NSButton!
    private var brightnessSlider: NSSlider!
    private var saturationSlider: NSSlider!
    private var browserGrantButtons: [NSButton: String] = [:]

    // Layout constants
    private let labelWidth: CGFloat = 120
    private let controlWidth: CGFloat = 200
    private let rowSpacing: CGFloat = 16
    private let viewWidth: CGFloat = 560

    init() {
        let screenFrame = NSScreen.main?.visibleFrame ?? .zero
        let width: CGFloat = 600
        let height: CGFloat = 700
        let x = screenFrame.midX - width / 2
        let y = screenFrame.midY - height / 2
        let frame = NSRect(x: x, y: y, width: width, height: height)

        super.init(
            contentRect: frame,
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )

        self.title = "Keystarter Settings"
        self.isReleasedWhenClosed = false
        self.minSize = NSSize(width: 600, height: 500)

        setupUI()
        setupKeyHandlers()
    }

    private func setupUI() {
        tabView = NSTabView(frame: contentView!.bounds.insetBy(dx: 10, dy: 10))
        tabView.autoresizingMask = [.width, .height]
        tabView.delegate = self

        generalTab = createGeneralTab()
        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = L("settings.tab.general")
        generalItem.view = generalTab
        tabView.addTabViewItem(generalItem)

        monitorTab = createMonitorTab()
        let monitorItem = NSTabViewItem(identifier: "monitor")
        monitorItem.label = L("settings.tab.monitor")
        monitorItem.view = monitorTab
        tabView.addTabViewItem(monitorItem)

        clipboardTab = createClipboardTab()
        let clipboardItem = NSTabViewItem(identifier: "clipboard")
        clipboardItem.label = L("settings.tab.clipboard")
        clipboardItem.view = clipboardTab
        tabView.addTabViewItem(clipboardItem)

        readlaterTab = createReadLaterTab()
        let readlaterItem = NSTabViewItem(identifier: "readlater")
        readlaterItem.label = L("settings.tab.readlater")
        readlaterItem.view = readlaterTab
        tabView.addTabViewItem(readlaterItem)

        notesTab = createNotesTab()
        let notesItem = NSTabViewItem(identifier: "notes")
        notesItem.label = L("settings.tab.notes")
        notesItem.view = notesTab
        tabView.addTabViewItem(notesItem)

        advancedTab = createAdvancedTab()
        let advancedItem = NSTabViewItem(identifier: "advanced")
        advancedItem.label = L("settings.tab.advanced")
        advancedItem.view = advancedTab
        tabView.addTabViewItem(advancedItem)

        aboutTab = createAboutTab()
        let aboutItem = NSTabViewItem(identifier: "about")
        aboutItem.label = L("settings.tab.about")
        aboutItem.view = aboutTab
        tabView.addTabViewItem(aboutItem)

        contentView?.addSubview(tabView)
    }

    // MARK: - Layout Helpers

    /// Wrap content in a top-aligned container that clears focus when clicked.
    private func wrapInTopAlignedContainer(_ stack: NSStackView) -> NSView {
        let container = ClickableView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor),
        ])
        return container
    }

    /// Build a row: right-aligned label on the left, control on the right.
    private func makeRow(label: String, control: NSView) -> NSStackView {
        let labelField = NSTextField(labelWithString: label)
        labelField.alignment = .right
        labelField.translatesAutoresizingMaskIntoConstraints = false
        labelField.widthAnchor.constraint(equalToConstant: labelWidth).isActive = true

        control.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [labelField, control])
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY
        return row
    }

    /// Build a vertical stack with consistent spacing.
    private func makeVerticalStack() -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = rowSpacing
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        return stack
    }

    // MARK: - General Tab

    private func createGeneralTab() -> NSView {
        let stack = makeVerticalStack()

        // Row: Theme
        let themePopup = NSPopUpButton()
        themePopup.addItem(withTitle: L("settings.theme.system"))
        themePopup.addItem(withTitle: L("settings.theme.light"))
        themePopup.addItem(withTitle: L("settings.theme.dark"))
        let savedTheme = UserDefaults.standard.string(forKey: "app.theme") ?? "system"
        switch savedTheme {
        case "light": themePopup.selectItem(at: 1)
        case "dark": themePopup.selectItem(at: 2)
        default: themePopup.selectItem(at: 0)
        }
        themePopup.target = self
        themePopup.action = #selector(themeChanged(_:))
        stack.addArrangedSubview(makeRow(label: L("settings.theme"), control: themePopup))

        // Row: Language
        let languagePopup = NSPopUpButton()
        for language in LocalizationManager.Language.allCases {
            languagePopup.addItem(withTitle: language.displayName)
        }
        languagePopup.selectItem(withTitle: LocalizationManager.shared.currentLanguage.displayName)
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged(_:))
        stack.addArrangedSubview(makeRow(label: L("settings.language"), control: languagePopup))

        // Row: Launcher Hotkey
        hotkeyRecorder = HotkeyRecorderButton()
        hotkeyRecorder.onKeyRecorded = { [weak self] recorder in
            self?.hotkeyChanged(recorder: recorder)
            recorder.window?.makeFirstResponder(nil)
        }
        let savedKeyCode = UserDefaults.standard.integer(forKey: "hotkey.keyCode")
        let savedModifiers = UserDefaults.standard.integer(forKey: "hotkey.modifiers")
        if savedKeyCode > 0 {
            hotkeyRecorder.setShortcut(
                keyCode: UInt16(savedKeyCode),
                modifiers: NSEvent.ModifierFlags(rawValue: UInt(savedModifiers)))
        } else {
            hotkeyRecorder.setShortcut(keyCode: UInt16(49), modifiers: .command)
        }
        stack.addArrangedSubview(
            makeRow(label: L("settings.launcherHotkey"), control: hotkeyRecorder))

        // Row: Window Switcher
        windowSwitcherCheckbox = NSButton(
            checkboxWithTitle: L("settings.windowSwitcher.enable"), target: self,
            action: #selector(windowSwitcherToggled(_:)))
        windowSwitcherCheckbox.state =
            (UserDefaults.standard.object(forKey: "windowSwitcher.enabled") as? Bool ?? true)
            ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: windowSwitcherCheckbox))

        // Row: Status Bar
        let statusBarPopup = NSPopUpButton()
        statusBarPopup.addItem(withTitle: L("settings.statusbar.system"))
        statusBarPopup.addItem(withTitle: L("settings.statusbar.light"))
        statusBarPopup.addItem(withTitle: L("settings.statusbar.dark"))
        statusBarPopup.addItem(withTitle: L("settings.statusbar.hidden"))
        let savedStatusBarTheme =
            UserDefaults.standard.string(forKey: "statusBar.theme") ?? "system"
        statusBarPopup.selectItem(withTitle: themeName(for: savedStatusBarTheme))
        statusBarPopup.target = self
        statusBarPopup.action = #selector(statusBarThemeChanged(_:))
        stack.addArrangedSubview(makeRow(label: L("settings.statusbar"), control: statusBarPopup))

        // Row: Corner Radius
        let cornerRadiusSlider = NSSlider(
            value: Double(AppearanceSettings.cornerRadius), minValue: 0, maxValue: 24, target: self,
            action: #selector(cornerRadiusChanged(_:)))
        cornerRadiusSlider.isContinuous = true
        cornerRadiusSlider.widthAnchor.constraint(equalToConstant: controlWidth).isActive = true
        cornerRadiusValueLabel = NSTextField(
            labelWithString: "\(Int(AppearanceSettings.cornerRadius))")
        cornerRadiusValueLabel.identifier = NSUserInterfaceItemIdentifier("cornerRadiusValue")
        cornerRadiusValueLabel.widthAnchor.constraint(equalToConstant: 50).isActive = true

        let cornerRadiusRow = NSStackView(views: [cornerRadiusSlider, cornerRadiusValueLabel])
        cornerRadiusRow.orientation = .horizontal
        cornerRadiusRow.spacing = 8
        cornerRadiusRow.alignment = .centerY
        stack.addArrangedSubview(
            makeRow(label: L("settings.cornerRadius"), control: cornerRadiusRow))

        // Row: Opacity
        let opacitySlider = NSSlider(
            value: Double(AppearanceSettings.opacity), minValue: 0.5, maxValue: 1.0, target: self,
            action: #selector(opacityChanged(_:)))
        opacitySlider.isContinuous = true
        opacitySlider.widthAnchor.constraint(equalToConstant: controlWidth).isActive = true
        opacityValueLabel = NSTextField(
            labelWithString: "\(Int(AppearanceSettings.opacity * 100))%")
        opacityValueLabel.identifier = NSUserInterfaceItemIdentifier("opacityValue")
        opacityValueLabel.widthAnchor.constraint(equalToConstant: 50).isActive = true

        let opacityRow = NSStackView(views: [opacitySlider, opacityValueLabel])
        opacityRow.orientation = .horizontal
        opacityRow.spacing = 8
        opacityRow.alignment = .centerY
        stack.addArrangedSubview(makeRow(label: L("settings.opacity"), control: opacityRow))

        // Row: Group By
        let groupByPopup = NSPopUpButton()
        groupByPopup.addItem(withTitle: L("settings.groupBy.frequency"))
        groupByPopup.addItem(withTitle: L("settings.groupBy.category"))
        groupByPopup.addItem(withTitle: L("settings.groupBy.letter"))
        let savedGroupBy = UserDefaults.standard.string(forKey: "launcher.groupBy") ?? "frequency"
        let selectedTitle: String
        switch savedGroupBy {
        case "letter": selectedTitle = L("settings.groupBy.letter")
        case "category": selectedTitle = L("settings.groupBy.category")
        default: selectedTitle = L("settings.groupBy.frequency")
        }
        groupByPopup.selectItem(withTitle: selectedTitle)
        groupByPopup.target = self
        groupByPopup.action = #selector(groupByChanged(_:))
        stack.addArrangedSubview(makeRow(label: L("settings.groupBy"), control: groupByPopup))

        // Row: Start at Login
        loginCheckbox = NSButton(
            checkboxWithTitle: L("settings.startAtLogin.checkbox"), target: self,
            action: #selector(loginItemChanged(_:)))
        loginCheckbox.state = UserDefaults.standard.bool(forKey: "startAtLogin") ? .on : .off
        stack.addArrangedSubview(makeRow(label: L("settings.startAtLogin"), control: loginCheckbox))

        // Row: Dock Icon
        let dockIconCheckbox = NSButton(
            checkboxWithTitle: L("settings.dockIcon.checkbox"), target: self,
            action: #selector(dockIconChanged(_:)))
        dockIconCheckbox.state = UserDefaults.standard.bool(forKey: "showDockIcon") ? .on : .off
        stack.addArrangedSubview(makeRow(label: L("settings.dockIcon"), control: dockIconCheckbox))

        // Row: Update
        let updateFrequencyPopup = NSPopUpButton()
        for frequency in UpdateManager.CheckFrequency.allCases {
            updateFrequencyPopup.addItem(withTitle: frequency.displayName)
        }
        updateFrequencyPopup.selectItem(withTitle: UpdateManager.shared.checkFrequency.displayName)
        updateFrequencyPopup.target = self
        updateFrequencyPopup.action = #selector(updateFrequencyChanged(_:))
        updateFrequencyPopup.widthAnchor.constraint(equalToConstant: 150).isActive = true

        let checkNowButton = NSButton(
            title: L("settings.update.checkNow"), target: self,
            action: #selector(checkForUpdatesNow))
        checkNowButton.bezelStyle = .rounded

        let updateRow = NSStackView(views: [updateFrequencyPopup, checkNowButton])
        updateRow.orientation = .horizontal
        updateRow.spacing = 12
        updateRow.alignment = .centerY
        stack.addArrangedSubview(makeRow(label: L("settings.update.frequency"), control: updateRow))

        // Row: Permissions
        let permissionsButton = NSButton(
            title: L("settings.permissions"), target: self, action: #selector(checkPermissions))
        permissionsButton.bezelStyle = .rounded
        stack.addArrangedSubview(makeRow(label: "", control: permissionsButton))

        // Section: Log
        let logLabel = NSTextField(labelWithString: L("settings.log"))
        logLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(logLabel)

        // Row: Enable Launcher Log
        let launcherLogCheckbox = NSButton(
            checkboxWithTitle: L("settings.launcher.log.enable"), target: self,
            action: #selector(launcherLogChanged(_:)))
        launcherLogCheckbox.state = LogSettings.shared.launcherLogEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: launcherLogCheckbox))

        // Log path
        let launcherLogPath = NSTextField()
        launcherLogPath.stringValue = LogSettings.shared.launcherLogPath
        launcherLogPath.isEditable = false
        launcherLogPath.isBezeled = true
        launcherLogPath.bezelStyle = .roundedBezel
        launcherLogPath.widthAnchor.constraint(equalToConstant: 400).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.log.path"), control: launcherLogPath))

        return wrapInTopAlignedContainer(stack)
    }

    // MARK: - Monitor Tab

    private func createMonitorTab() -> NSView {
        let stack = makeVerticalStack()

        // Row: Enable Monitor
        monitorEnabledCheckbox = NSButton(
            checkboxWithTitle: L("settings.monitor.enable"), target: self,
            action: #selector(monitorEnabledChanged(_:)))
        let monitorEnabled =
            UserDefaults.standard.object(forKey: "status.monitor.enabled") as? Bool ?? true
        monitorEnabledCheckbox.state = monitorEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: monitorEnabledCheckbox))

        // Section: Status Bar Modules
        let modulesLabel = NSTextField(labelWithString: L("settings.monitor.modules"))
        modulesLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(modulesLabel)

        // Row: CPU Module
        let cpuCheckbox = NSButton(
            checkboxWithTitle: L("status.cpu.displayName"), target: self,
            action: #selector(cpuModuleChanged(_:)))
        cpuCheckbox.state = UserDefaults.standard.bool(forKey: "status.cpu.enabled") ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: cpuCheckbox))

        // Row: Memory Module + Bar Color (same row)
        let memoryCheckbox = NSButton(
            checkboxWithTitle: L("status.memory.displayName"), target: self,
            action: #selector(memoryModuleChanged(_:)))
        memoryCheckbox.state =
            UserDefaults.standard.bool(forKey: "status.memory.enabled") ? .on : .off

        let memoryColorPopup = NSPopUpButton()
        let savedMemoryColor =
            UserDefaults.standard.string(forKey: "status.memory.barColor") ?? "White"
        for (name, color) in MemoryModule.availableColors {
            // Use translated name for display, but keep original name as key
            let displayName = L("settings.memory.color.\(name.lowercased())")
            let item = memoryColorPopup.menu?.addItem(
                withTitle: displayName, action: nil, keyEquivalent: "")
            // Create a simple colored square image
            let size = NSSize(width: 12, height: 12)
            let image = NSImage(size: size)
            image.lockFocus()
            color.set()
            let rect = NSRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let path = NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
            path.fill()
            image.unlockFocus()
            item?.image = image
            item?.representedObject = name  // Store original name for matching
        }
        // Select item by representedObject (original name)
        for item in memoryColorPopup.menu?.items ?? [] {
            if (item.representedObject as? String) == savedMemoryColor {
                memoryColorPopup.select(item)
                break
            }
        }
        memoryColorPopup.target = self
        memoryColorPopup.action = #selector(memoryBarColorChanged(_:))
        memoryColorPopup.widthAnchor.constraint(equalToConstant: 80).isActive = true

        let memoryRow = NSStackView(views: [memoryCheckbox, memoryColorPopup])
        memoryRow.orientation = .horizontal
        memoryRow.spacing = 12
        memoryRow.alignment = .centerY
        stack.addArrangedSubview(makeRow(label: "", control: memoryRow))

        // Row: Network Module
        let networkCheckbox = NSButton(
            checkboxWithTitle: L("status.network.displayName"), target: self,
            action: #selector(networkModuleChanged(_:)))
        networkCheckbox.state =
            UserDefaults.standard.bool(forKey: "status.network.enabled") ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: networkCheckbox))

        // Row: Disk Module
        let diskCheckbox = NSButton(
            checkboxWithTitle: L("status.disk.displayName"), target: self,
            action: #selector(diskModuleChanged(_:)))
        diskCheckbox.state = UserDefaults.standard.bool(forKey: "status.disk.enabled") ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: diskCheckbox))

        // Row: GPU Module
        let gpuCheckbox = NSButton(
            checkboxWithTitle: L("status.gpu.displayName"), target: self,
            action: #selector(gpuModuleChanged(_:)))
        gpuCheckbox.state = UserDefaults.standard.bool(forKey: "status.gpu.enabled") ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: gpuCheckbox))

        // Row: Sensor Module
        let sensorCheckbox = NSButton(
            checkboxWithTitle: L("status.sensor.displayName"), target: self,
            action: #selector(sensorModuleChanged(_:)))
        sensorCheckbox.state =
            UserDefaults.standard.bool(forKey: "status.sensor.enabled") ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: sensorCheckbox))

        // Section: Log
        let logLabel = NSTextField(labelWithString: L("settings.log"))
        logLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(logLabel)

        // Row: Enable Monitor Log
        let monitorLogCheckbox = NSButton(
            checkboxWithTitle: L("settings.monitor.log.enable"), target: self,
            action: #selector(monitorLogChanged(_:)))
        monitorLogCheckbox.state = LogSettings.shared.monitorLogEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: monitorLogCheckbox))

        // Log path
        let monitorLogPath = NSTextField()
        monitorLogPath.stringValue = LogSettings.shared.monitorLogPath
        monitorLogPath.isEditable = false
        monitorLogPath.isBezeled = true
        monitorLogPath.bezelStyle = .roundedBezel
        monitorLogPath.widthAnchor.constraint(equalToConstant: 400).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.log.path"), control: monitorLogPath))

        return wrapInTopAlignedContainer(stack)
    }

    // MARK: - Clipboard Tab

    private func createClipboardTab() -> NSView {
        let stack = makeVerticalStack()

        // Row: Enable Clipboard
        clipboardEnabledCheckbox = NSButton(
            checkboxWithTitle: L("settings.clipboard.enable"), target: self,
            action: #selector(clipboardEnabledChanged(_:)))
        let clipboardEnabled =
            UserDefaults.standard.object(forKey: "clipboard.enabled") as? Bool ?? true
        clipboardEnabledCheckbox.state = clipboardEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: clipboardEnabledCheckbox))

        // Row: Hotkey
        clipboardHotkeyRecorder = HotkeyRecorderButton()
        clipboardHotkeyRecorder.onKeyRecorded = { [weak self] recorder in
            self?.clipboardHotkeyChanged(recorder: recorder)
            recorder.window?.makeFirstResponder(nil)
        }
        let savedKeyCode = UserDefaults.standard.integer(forKey: "clipboard.hotkey.keyCode")
        let savedModifiers = UserDefaults.standard.integer(forKey: "clipboard.hotkey.modifiers")
        if savedKeyCode > 0 {
            clipboardHotkeyRecorder.setShortcut(
                keyCode: UInt16(savedKeyCode),
                modifiers: NSEvent.ModifierFlags(rawValue: UInt(savedModifiers)))
        } else {
            clipboardHotkeyRecorder.setShortcut(keyCode: UInt16(9), modifiers: [.command, .shift])
        }
        stack.addArrangedSubview(
            makeRow(label: L("settings.clipboard.hotkey"), control: clipboardHotkeyRecorder))

        // Row: Max Count
        maxCountField = NSTextField()
        let currentMaxCount =
            UserDefaults.standard.integer(forKey: "clipboard.maxCount") > 0
            ? UserDefaults.standard.integer(forKey: "clipboard.maxCount") : 500
        maxCountField.stringValue = String(currentMaxCount)
        maxCountField.delegate = self
        maxCountField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        stack.addArrangedSubview(
            makeRow(label: L("settings.clipboard.maxCount"), control: maxCountField))

        // Row: Max Days
        maxDaysField = NSTextField()
        maxDaysField.stringValue = String(
            UserDefaults.standard.integer(forKey: "clipboard.maxDays") > 0
                ? UserDefaults.standard.integer(forKey: "clipboard.maxDays") : 30)
        maxDaysField.delegate = self
        maxDaysField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        stack.addArrangedSubview(
            makeRow(label: L("settings.clipboard.maxDays"), control: maxDaysField))

        // Row: Clear
        let clearButton = NSButton(
            title: L("settings.clipboard.clear"), target: self,
            action: #selector(clearClipboardHistory))
        clearButton.bezelStyle = .rounded
        stack.addArrangedSubview(makeRow(label: "", control: clearButton))

        // Section: Log
        let logLabel = NSTextField(labelWithString: L("settings.log"))
        logLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(logLabel)

        // Row: Enable Clipboard Log
        let clipboardLogCheckbox = NSButton(
            checkboxWithTitle: L("settings.clipboard.log.enable"), target: self,
            action: #selector(clipboardLogChanged(_:)))
        clipboardLogCheckbox.state = LogSettings.shared.clipboardLogEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: clipboardLogCheckbox))

        // Log path
        let clipboardLogPath = NSTextField()
        clipboardLogPath.stringValue = LogSettings.shared.clipboardLogPath
        clipboardLogPath.isEditable = false
        clipboardLogPath.isBezeled = true
        clipboardLogPath.bezelStyle = .roundedBezel
        clipboardLogPath.widthAnchor.constraint(equalToConstant: 400).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.log.path"), control: clipboardLogPath))

        return wrapInTopAlignedContainer(stack)
    }

    // MARK: - Read Later Tab

    private func createReadLaterTab() -> NSView {
        let stack = makeVerticalStack()

        // Row: Hotkey
        readlaterHotkeyRecorder = HotkeyRecorderButton()
        readlaterHotkeyRecorder.onKeyRecorded = { [weak self] recorder in
            self?.readlaterHotkeyChanged(recorder: recorder)
            recorder.window?.makeFirstResponder(nil)
        }
        let savedKeyCode = UserDefaults.standard.integer(forKey: "readlater.hotkey.keyCode")
        let savedModifiers = UserDefaults.standard.integer(forKey: "readlater.hotkey.modifiers")
        if savedKeyCode > 0 {
            readlaterHotkeyRecorder.setShortcut(
                keyCode: UInt16(savedKeyCode),
                modifiers: NSEvent.ModifierFlags(rawValue: UInt(savedModifiers)))
        } else {
            // Default: Cmd+Option+S (keyCode 1)
            readlaterHotkeyRecorder.setShortcut(keyCode: UInt16(1), modifiers: [.command, .option])
        }
        stack.addArrangedSubview(
            makeRow(label: L("readlater.hotkey"), control: readlaterHotkeyRecorder))

        // Row: Auto delete after opening
        let autoDelete =
            UserDefaults.standard.object(forKey: "readlater.autoDelete") as? Bool ?? true
        let autoDeleteCheckbox = NSButton(
            checkboxWithTitle: L("readlater.autoDelete"), target: self,
            action: #selector(readlaterAutoDeleteChanged(_:)))
        autoDeleteCheckbox.state = autoDelete ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: autoDeleteCheckbox))

        // Section: Log
        let logLabel = NSTextField(labelWithString: L("settings.log"))
        logLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(logLabel)

        // Row: Enable Read Later Log
        let logCheckbox = NSButton(
            checkboxWithTitle: L("readlater.log.enable"), target: self,
            action: #selector(readlaterLogChanged(_:)))
        logCheckbox.state = LogSettings.shared.readlaterLogEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: logCheckbox))

        // Log path
        let logPath = NSTextField()
        logPath.stringValue = LogSettings.shared.readlaterLogPath
        logPath.isEditable = false
        logPath.isBezeled = true
        logPath.bezelStyle = .roundedBezel
        logPath.widthAnchor.constraint(equalToConstant: 400).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.log.path"), control: logPath))

        return wrapInTopAlignedContainer(stack)
    }

    @objc private func readlaterLogChanged(_ sender: NSButton) {
        LogSettings.shared.readlaterLogEnabled = sender.state == .on
    }

    @objc private func readlaterHotkeyChanged(recorder: HotkeyRecorderButton) {
        let keyCode = recorder.keyCode
        let modifiers = recorder.modifiers

        // Update hotkey
        (NSApp.delegate as? AppDelegate)?.updateReadLaterHotkey(
            keyCode: keyCode, modifiers: modifiers)

        // Save to UserDefaults
        UserDefaults.standard.set(Int(keyCode), forKey: "readlater.hotkey.keyCode")
        UserDefaults.standard.set(Int(modifiers.rawValue), forKey: "readlater.hotkey.modifiers")
    }

    @objc private func readlaterAutoDeleteChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "readlater.autoDelete")
    }

    // MARK: - Notes Tab

    private func createNotesTab() -> NSView {
        let stack = makeVerticalStack()

        // Row: Enable Notes
        let notesEnabled = UserDefaults.standard.object(forKey: "notes.enabled") as? Bool ?? true
        notesEnabledCheckbox = NSButton(
            checkboxWithTitle: L("notes.enabled"), target: self,
            action: #selector(notesEnabledChanged(_:)))
        notesEnabledCheckbox.state = notesEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: notesEnabledCheckbox))

        // Row: Hotkey
        notesHotkeyRecorder = HotkeyRecorderButton()
        notesHotkeyRecorder.onKeyRecorded = { [weak self] recorder in
            self?.notesHotkeyChanged(recorder: recorder)
            recorder.window?.makeFirstResponder(nil)
        }
        let savedKeyCode = UserDefaults.standard.integer(forKey: "notes.hotkey.keyCode")
        let savedModifiers = UserDefaults.standard.integer(forKey: "notes.hotkey.modifiers")
        if savedKeyCode > 0 {
            notesHotkeyRecorder.setShortcut(
                keyCode: UInt16(savedKeyCode),
                modifiers: NSEvent.ModifierFlags(rawValue: UInt(savedModifiers)))
        } else {
            // Default: Cmd+Option+N (keyCode 45)
            notesHotkeyRecorder.setShortcut(keyCode: UInt16(45), modifiers: [.command, .option])
        }
        stack.addArrangedSubview(makeRow(label: L("notes.hotkey"), control: notesHotkeyRecorder))

        // Row: Font
        let fontRow = NSStackView()
        fontRow.orientation = .horizontal
        fontRow.spacing = 8

        let font = NoteWindow.getNoteFont()
        notesFontButton = NSButton(
            title: "\(font.fontName) - \(Int(font.pointSize))pt", target: self,
            action: #selector(selectNotesFont(_:)))
        notesFontButton.bezelStyle = .rounded
        fontRow.addArrangedSubview(notesFontButton)

        let fontLabel = NSTextField(labelWithString: L("notes.font.hint"))
        fontLabel.textColor = .secondaryLabelColor
        fontRow.addArrangedSubview(fontLabel)

        stack.addArrangedSubview(makeRow(label: L("notes.font"), control: fontRow))

        // Row: Light Mode Color
        notesLightColorWell = NSColorWell()
        // Load saved light color or default
        if let colorData = UserDefaults.standard.data(forKey: "note.lightColor"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
            notesLightColorWell.color = color
        } else {
            notesLightColorWell.color = NoteWindow.defaultLightColor
        }
        notesLightColorWell.target = self
        notesLightColorWell.action = #selector(notesLightColorChanged(_:))
        notesLightColorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true

        stack.addArrangedSubview(makeRow(label: L("notes.lightColor"), control: notesLightColorWell))

        // Row: Dark Mode Color
        notesDarkColorWell = NSColorWell()
        // Load saved dark color or default
        if let colorData = UserDefaults.standard.data(forKey: "note.darkColor"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
            notesDarkColorWell.color = color
        } else {
            notesDarkColorWell.color = NoteWindow.defaultDarkColor
        }
        notesDarkColorWell.target = self
        notesDarkColorWell.action = #selector(notesDarkColorChanged(_:))
        notesDarkColorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true

        stack.addArrangedSubview(makeRow(label: L("notes.darkColor"), control: notesDarkColorWell))

        // Add Reset button to color panel (shared between both color wells)
        let colorResetButton = NSButton(
            title: L("notes.reset"), target: self, action: #selector(resetCurrentColorWell(_:)))
        colorResetButton.bezelStyle = .rounded
        let colorAccessoryView = NSView(frame: NSRect(x: 0, y: 0, width: 80, height: 30))
        colorResetButton.frame = NSRect(x: 0, y: 0, width: 70, height: 24)
        colorAccessoryView.addSubview(colorResetButton)
        NSColorPanel.shared.accessoryView = colorAccessoryView

        // Section: Log
        let logLabel = NSTextField(labelWithString: L("settings.log"))
        logLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(logLabel)

        // Row: Enable Notes Log
        let notesLogCheckbox = NSButton(
            checkboxWithTitle: L("settings.notes.log.enable"), target: self,
            action: #selector(notesLogChanged(_:)))
        notesLogCheckbox.state = LogSettings.shared.notesLogEnabled ? .on : .off
        stack.addArrangedSubview(makeRow(label: "", control: notesLogCheckbox))

        // Log path
        let notesLogPath = NSTextField()
        notesLogPath.stringValue = LogSettings.shared.notesLogPath
        notesLogPath.isEditable = false
        notesLogPath.isBezeled = true
        notesLogPath.bezelStyle = .roundedBezel
        notesLogPath.widthAnchor.constraint(equalToConstant: 400).isActive = true
        stack.addArrangedSubview(makeRow(label: L("settings.log.path"), control: notesLogPath))

        return wrapInTopAlignedContainer(stack)
    }

    @objc private func notesEnabledChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "notes.enabled")
        (NSApp.delegate as? AppDelegate)?.updateNotesEnabled(enabled)
    }

    @objc private func notesHotkeyChanged(recorder: HotkeyRecorderButton) {
        let keyCode = recorder.keyCode
        let modifiers = recorder.modifiers

        (NSApp.delegate as? AppDelegate)?.updateNotesHotkey(keyCode: keyCode, modifiers: modifiers)

        UserDefaults.standard.set(Int(keyCode), forKey: "notes.hotkey.keyCode")
        UserDefaults.standard.set(Int(modifiers.rawValue), forKey: "notes.hotkey.modifiers")
    }

    @objc private func selectNotesFont(_ sender: NSButton) {
        let fontManager = NSFontManager.shared
        fontManager.target = self
        fontManager.action = #selector(fontManagerChanged(_:))
        fontManager.setSelectedFont(NoteWindow.getNoteFont(), isMultiple: false)

        // Add Reset button to font panel
        let resetButton = NSButton(
            title: L("notes.reset"), target: self, action: #selector(resetNotesFont(_:)))
        resetButton.bezelStyle = .rounded
        let accessoryView = NSView(frame: NSRect(x: 0, y: 0, width: 80, height: 30))
        resetButton.frame = NSRect(x: 0, y: 0, width: 70, height: 24)
        accessoryView.addSubview(resetButton)
        NSFontPanel.shared.accessoryView = accessoryView

        NSFontPanel.shared.makeKeyAndOrderFront(nil)
    }

    @objc private func fontManagerChanged(_ sender: Any?) {
        let font = NSFontManager.shared.selectedFont ?? NoteWindow.getNoteFont()
        notesFontButton?.title = "\(font.fontName) - \(Int(font.pointSize))pt"
        UserDefaults.standard.set(font.fontName, forKey: "note.fontName")
        UserDefaults.standard.set(Double(font.pointSize), forKey: "note.fontSize")
        NoteClient.shared.updateAppearance()
    }

    @objc private func notesLightColorChanged(_ sender: NSColorWell) {
        let color = sender.color
        if let colorData = try? NSKeyedArchiver.archivedData(
            withRootObject: color, requiringSecureCoding: false)
        {
            UserDefaults.standard.set(colorData, forKey: "note.lightColor")
        }
        NoteClient.shared.updateAppearance()
    }

    @objc private func notesDarkColorChanged(_ sender: NSColorWell) {
        let color = sender.color
        if let colorData = try? NSKeyedArchiver.archivedData(
            withRootObject: color, requiringSecureCoding: false)
        {
            UserDefaults.standard.set(colorData, forKey: "note.darkColor")
        }
        NoteClient.shared.updateAppearance()
    }

    @objc private func resetNotesFont(_ sender: NSButton) {
        UserDefaults.standard.removeObject(forKey: "note.fontName")
        UserDefaults.standard.removeObject(forKey: "note.fontSize")
        let font = NoteWindow.getNoteFont()
        notesFontButton?.title = "\(font.fontName) - \(Int(font.pointSize))pt"
        NSFontManager.shared.setSelectedFont(font, isMultiple: false)
        NoteClient.shared.updateAppearance()
    }

    @objc private func resetNotesLightColor(_ sender: NSButton) {
        UserDefaults.standard.removeObject(forKey: "note.lightColor")
        notesLightColorWell?.color = NoteWindow.defaultLightColor
        NoteClient.shared.updateAppearance()
    }

    @objc private func resetNotesDarkColor(_ sender: NSButton) {
        UserDefaults.standard.removeObject(forKey: "note.darkColor")
        notesDarkColorWell?.color = NoteWindow.defaultDarkColor
        NoteClient.shared.updateAppearance()
    }

    @objc private func resetCurrentColorWell(_ sender: NSButton) {
        // Determine which color well is active based on NSColorPanel
        let panel = NSColorPanel.shared
        // Check if the panel color matches light or dark color well
        if let lightWell = notesLightColorWell, panel.color == lightWell.color {
            UserDefaults.standard.removeObject(forKey: "note.lightColor")
            lightWell.color = NoteWindow.defaultLightColor
            panel.color = NoteWindow.defaultLightColor
            NoteClient.shared.updateAppearance()
        } else if let darkWell = notesDarkColorWell, panel.color == darkWell.color {
            UserDefaults.standard.removeObject(forKey: "note.darkColor")
            darkWell.color = NoteWindow.defaultDarkColor
            panel.color = NoteWindow.defaultDarkColor
            NoteClient.shared.updateAppearance()
        }
    }

    /// Update Notes checkbox state.
    func updateNotesEnabled(enabled: Bool) {
        notesEnabledCheckbox?.state = enabled ? .on : .off
    }

    // MARK: - Advanced Tab

    private func createAdvancedTab() -> NSView {
        let stack = makeVerticalStack()

        // File content search - put at top to save space
        let contentEnabled =
            UserDefaults.standard.object(forKey: "index.fileContent") as? Bool ?? true
        let contentCheckbox = NSButton(
            checkboxWithTitle: L("settings.index.content.enable"), target: self,
            action: #selector(contentIndexChanged(_:)))
        contentCheckbox.state = contentEnabled ? .on : .off
        stack.addArrangedSubview(
            makeRow(label: L("settings.index.content"), control: contentCheckbox))

        // Power management section
        let powerHeader = NSTextField(labelWithString: L("settings.power.title"))
        powerHeader.font = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
        stack.addArrangedSubview(powerHeader)

        // Prevent display sleep
        let preventDisplay = UserDefaults.standard.bool(forKey: "power.preventDisplaySleep")
        let displayCheckbox = NSButton(
            checkboxWithTitle: L("settings.power.preventDisplaySleep"), target: self,
            action: #selector(preventDisplaySleepChanged(_:)))
        displayCheckbox.state = preventDisplay ? .on : .off
        stack.addArrangedSubview(displayCheckbox)

        // Prevent system sleep
        let preventSystem = UserDefaults.standard.bool(forKey: "power.preventSystemSleep")
        let systemCheckbox = NSButton(
            checkboxWithTitle: L("settings.power.preventSystemSleep"), target: self,
            action: #selector(preventSystemSleepChanged(_:)))
        systemCheckbox.state = preventSystem ? .on : .off
        stack.addArrangedSubview(systemCheckbox)

        // Section: Dark Mode Icon Adjustment
        let darkModeLabel = NSTextField(labelWithString: L("settings.darkModeIcon.title"))
        darkModeLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stack.addArrangedSubview(darkModeLabel)

        // Info label
        let infoLabel = NSTextField(wrappingLabelWithString: L("settings.darkModeIcon.info"))
        infoLabel.font = .systemFont(ofSize: 11)
        infoLabel.textColor = .secondaryLabelColor
        infoLabel.maximumNumberOfLines = 2
        stack.addArrangedSubview(infoLabel)

        // Checkbox: Enable dark mode icon adjustment
        let enabled = UserDefaults.standard.bool(forKey: "appearance.darkModeIconEnabled")
        darkModeIconCheckbox = NSButton(
            checkboxWithTitle: L("settings.darkModeIcon.enable"), target: self,
            action: #selector(darkModeIconEnabledChanged(_:)))
        darkModeIconCheckbox.state = enabled ? .on : .off
        stack.addArrangedSubview(darkModeIconCheckbox)

        // Row: Icon Brightness (dark mode)
        brightnessSlider = NSSlider(
            value: Double(AppearanceSettings.iconBrightness), minValue: -0.5, maxValue: 0.5,
            target: self, action: #selector(iconBrightnessChanged(_:)))
        brightnessSlider.isContinuous = true
        brightnessSlider.widthAnchor.constraint(equalToConstant: controlWidth).isActive = true
        brightnessSlider.isEnabled = enabled
        iconBrightnessValueLabel = NSTextField(
            labelWithString: "\(Int((1 + AppearanceSettings.iconBrightness) * 100))%")
        iconBrightnessValueLabel.identifier = NSUserInterfaceItemIdentifier("iconBrightnessValue")
        iconBrightnessValueLabel.widthAnchor.constraint(equalToConstant: 50).isActive = true

        let brightnessRow = NSStackView(views: [brightnessSlider, iconBrightnessValueLabel])
        brightnessRow.orientation = .horizontal
        brightnessRow.spacing = 8
        brightnessRow.alignment = .centerY
        stack.addArrangedSubview(
            makeRow(label: L("settings.darkModeIcon.brightness"), control: brightnessRow))

        // Row: Icon Saturation (dark mode)
        saturationSlider = NSSlider(
            value: Double(AppearanceSettings.iconSaturation), minValue: 0.0, maxValue: 2.0,
            target: self, action: #selector(iconSaturationChanged(_:)))
        saturationSlider.isContinuous = true
        saturationSlider.widthAnchor.constraint(equalToConstant: controlWidth).isActive = true
        saturationSlider.isEnabled = enabled
        iconSaturationValueLabel = NSTextField(
            labelWithString: "\(Int(AppearanceSettings.iconSaturation * 100))%")
        iconSaturationValueLabel.identifier = NSUserInterfaceItemIdentifier("iconSaturationValue")
        iconSaturationValueLabel.widthAnchor.constraint(equalToConstant: 50).isActive = true

        let saturationRow = NSStackView(views: [saturationSlider, iconSaturationValueLabel])
        saturationRow.orientation = .horizontal
        saturationRow.spacing = 8
        saturationRow.alignment = .centerY
        stack.addArrangedSubview(
            makeRow(label: L("settings.darkModeIcon.saturation"), control: saturationRow))

        // Row: Ignored Apps label
        let ignoredLabel = NSTextField(labelWithString: L("settings.advanced.hiddenApps"))
        stack.addArrangedSubview(ignoredLabel)

        // Table view for ignored apps
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.widthAnchor.constraint(equalToConstant: 400).isActive = true
        scrollView.heightAnchor.constraint(equalToConstant: 200).isActive = true

        let tableView = NSTableView()
        tableView.identifier = NSUserInterfaceItemIdentifier("ignoredAppsTable")
        tableView.headerView = nil
        tableView.rowHeight = 28
        tableView.intercellSpacing = NSSize(width: 0, height: 2)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("appPath"))
        column.width = 380
        tableView.addTableColumn(column)
        tableView.delegate = self
        tableView.dataSource = self

        scrollView.documentView = tableView
        stack.addArrangedSubview(scrollView)

        // Empty label
        let emptyLabel = NSTextField(labelWithString: L("settings.advanced.hiddenApps.empty"))
        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.identifier = NSUserInterfaceItemIdentifier("emptyLabel")
        emptyLabel.isHidden = !HiddenAppsManager.shared.getAllHidden().isEmpty
        emptyLabel.widthAnchor.constraint(equalToConstant: 400).isActive = true
        stack.addArrangedSubview(emptyLabel)

        // Buttons row
        let addButton = NSButton(
            title: L("settings.advanced.hiddenApps.add"), target: self,
            action: #selector(addIgnoredApp))
        addButton.bezelStyle = .rounded
        let removeButton = NSButton(
            title: L("settings.advanced.hiddenApps.remove"), target: self,
            action: #selector(removeIgnoredApp))
        removeButton.bezelStyle = .rounded

        let buttonRow = NSStackView(views: [addButton, removeButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 12
        buttonRow.alignment = .centerY
        stack.addArrangedSubview(buttonRow)

        return wrapInTopAlignedContainer(stack)
    }

    @objc private func launcherLogChanged(_ sender: NSButton) {
        LogSettings.shared.launcherLogEnabled = sender.state == .on
    }

    @objc private func monitorLogChanged(_ sender: NSButton) {
        LogSettings.shared.monitorLogEnabled = sender.state == .on
    }

    @objc private func clipboardLogChanged(_ sender: NSButton) {
        LogSettings.shared.clipboardLogEnabled = sender.state == .on
    }

    @objc private func notesLogChanged(_ sender: NSButton) {
        LogSettings.shared.notesLogEnabled = sender.state == .on
    }

    @objc private func preventDisplaySleepChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "power.preventDisplaySleep")
        PowerManager.shared.preventDisplaySleep = enabled
    }

    @objc private func preventSystemSleepChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "power.preventSystemSleep")
        PowerManager.shared.preventSystemSleep = enabled
    }

    @objc private func addIgnoredApp() {
        let openPanel = NSOpenPanel()
        openPanel.title = L("settings.advanced.hiddenApps.addTitle")
        openPanel.allowedContentTypes = [.applicationBundle]
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true
        openPanel.allowsMultipleSelection = false
        openPanel.directoryURL = URL(fileURLWithPath: "/Applications")

        if openPanel.runModal() == .OK, let url = openPanel.url {
            HiddenAppsManager.shared.hide(path: url.path)
            refreshIgnoredAppsTable()
        }
    }

    @objc private func removeIgnoredApp() {
        // Find table view by recursive search
        func findTableView(in view: NSView) -> NSTableView? {
            if let scrollView = view as? NSScrollView,
                let tableView = scrollView.documentView as? NSTableView,
                tableView.identifier?.rawValue == "ignoredAppsTable"
            {
                return tableView
            }
            for subview in view.subviews {
                if let found = findTableView(in: subview) {
                    return found
                }
            }
            return nil
        }

        guard let tableView = advancedTab.flatMap({ findTableView(in: $0) }) else { return }
        let selectedRow = tableView.selectedRow
        guard selectedRow >= 0 else { return }

        let ignoredApps = HiddenAppsManager.shared.getAllHidden()
        guard selectedRow < ignoredApps.count else { return }

        let pathToRemove = ignoredApps[selectedRow]
        HiddenAppsManager.shared.unhide(path: pathToRemove)
        refreshIgnoredAppsTable()
    }

    private func refreshIgnoredAppsTable() {
        // Find table view by recursive search
        func findTableView(in view: NSView) -> NSTableView? {
            if let scrollView = view as? NSScrollView,
                let tableView = scrollView.documentView as? NSTableView,
                tableView.identifier?.rawValue == "ignoredAppsTable"
            {
                return tableView
            }
            for subview in view.subviews {
                if let found = findTableView(in: subview) {
                    return found
                }
            }
            return nil
        }

        guard let tableView = advancedTab.flatMap({ findTableView(in: $0) }) else { return }
        tableView.reloadData()

        // Find empty label
        func findEmptyLabel(in view: NSView) -> NSTextField? {
            if let label = view as? NSTextField, label.identifier?.rawValue == "emptyLabel" {
                return label
            }
            for subview in view.subviews {
                if let found = findEmptyLabel(in: subview) {
                    return found
                }
            }
            return nil
        }

        if let emptyLabel = advancedTab.flatMap({ findEmptyLabel(in: $0) }) {
            emptyLabel.isHidden = !HiddenAppsManager.shared.getAllHidden().isEmpty
        }
    }

    // MARK: - About Tab

    private func createAboutTab() -> NSView {
        let container = ClickableView()

        // App Icon
        let appIcon = NSImageView()
        if let icnsPath = Bundle.main.path(forResource: "Keystarter", ofType: "icns"),
            let image = NSImage(contentsOfFile: icnsPath)
        {
            appIcon.image = image
        } else {
            appIcon.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
            appIcon.contentTintColor = .controlAccentColor
        }
        appIcon.translatesAutoresizingMaskIntoConstraints = false
        appIcon.widthAnchor.constraint(equalToConstant: 80).isActive = true
        appIcon.heightAnchor.constraint(equalToConstant: 80).isActive = true
        container.addSubview(appIcon)

        // App Name
        let nameLabel = NSTextField(labelWithString: "Keystarter")
        nameLabel.font = .systemFont(ofSize: 22, weight: .semibold)
        nameLabel.alignment = .center
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(nameLabel)

        // Version
        let version =
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let versionLabel = NSTextField(
            labelWithString: String(format: L("settings.about.version"), version))
        versionLabel.alignment = .center
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(versionLabel)

        // Copyright
        let copyrightLabel = NSTextField(labelWithString: L("settings.about.copyright"))
        copyrightLabel.alignment = .center
        copyrightLabel.textColor = .secondaryLabelColor
        copyrightLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(copyrightLabel)

        // GitHub link
        let githubButton = NSButton(
            title: "github.com/J-Liu/Keystarter", target: self, action: #selector(openGitHub))
        githubButton.bezelStyle = .rounded
        githubButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(githubButton)

        // Check for Updates button
        let checkUpdatesButton = NSButton(
            title: L("menu.checkUpdates"), target: self, action: #selector(checkForUpdatesNow))
        checkUpdatesButton.bezelStyle = .rounded
        checkUpdatesButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(checkUpdatesButton)

        // License and Notice buttons in a row
        let licenseButton = NSButton(
            title: L("settings.about.license"), target: self, action: #selector(showLicense))
        licenseButton.bezelStyle = .rounded
        let noticeButton = NSButton(
            title: L("settings.about.notice"), target: self, action: #selector(showNotice))
        noticeButton.bezelStyle = .rounded

        let buttonRow = NSStackView(views: [licenseButton, noticeButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 16
        buttonRow.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(buttonRow)

        NSLayoutConstraint.activate([
            appIcon.topAnchor.constraint(equalTo: container.topAnchor, constant: 40),
            appIcon.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            nameLabel.topAnchor.constraint(equalTo: appIcon.bottomAnchor, constant: 16),
            nameLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            versionLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 8),
            versionLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            copyrightLabel.topAnchor.constraint(equalTo: versionLabel.bottomAnchor, constant: 8),
            copyrightLabel.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            githubButton.topAnchor.constraint(equalTo: copyrightLabel.bottomAnchor, constant: 24),
            githubButton.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            checkUpdatesButton.topAnchor.constraint(
                equalTo: githubButton.bottomAnchor, constant: 12),
            checkUpdatesButton.centerXAnchor.constraint(equalTo: container.centerXAnchor),

            buttonRow.topAnchor.constraint(equalTo: checkUpdatesButton.bottomAnchor, constant: 12),
            buttonRow.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            buttonRow.bottomAnchor.constraint(
                lessThanOrEqualTo: container.bottomAnchor, constant: -20),
        ])

        return container
    }

    // MARK: - Key Handlers

    private func setupKeyHandlers() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isVisible else { return event }
            // When recording hotkey, let the recorder handle it (don't intercept)
            if HotkeyRecorderButton.isAnyRecording { return event }

            // If there's a sheet attached, close the sheet instead of the window
            if let sheet = self.attachedSheet {
                if event.keyCode == 53 {  // Esc
                    NSApp.endSheet(sheet)
                    return nil
                }
                if event.modifierFlags.contains(.command) && event.keyCode == 13 {  // Cmd+W
                    NSApp.endSheet(sheet)
                    return nil
                }
                return event
            }

            if event.keyCode == 53 {  // Esc
                // If there's a focused control, clear focus first
                if firstResponder != nil && firstResponder != self {
                    makeFirstResponder(nil)
                    return nil
                }
                // Otherwise close window
                self.close()
                return nil
            }
            if event.modifierFlags.contains(.command) && event.keyCode == 13 {  // Cmd+W
                self.close()
                return nil
            }
            return event
        }
    }

    // MARK: - Actions

    private func themeName(for key: String) -> String {
        switch key {
        case "light": return L("settings.statusbar.light")
        case "dark": return L("settings.statusbar.dark")
        case "hidden": return L("settings.statusbar.hidden")
        default: return L("settings.statusbar.system")
        }
    }

    private func hotkeyChanged(recorder: HotkeyRecorderButton) {
        (NSApp.delegate as? AppDelegate)?.updateHotkey(
            keyCode: recorder.keyCode, modifiers: recorder.modifiers)
    }

    @objc private func windowSwitcherToggled(_ sender: NSButton) {
        let enabled = sender.state == .on
        (NSApp.delegate as? AppDelegate)?.updateWindowSwitcherState(enabled: enabled)
    }

    /// Update Window Switcher checkbox state.
    func updateWindowSwitcherState(enabled: Bool) {
        windowSwitcherCheckbox?.state = enabled ? .on : .off
    }

    @objc private func languageChanged(_ sender: NSPopUpButton) {
        let language =
            LocalizationManager.Language.allCases.first { $0.displayName == sender.title }
            ?? .english
        LocalizationManager.shared.currentLanguage = language
        recreateUI()
    }

    private func recreateUI() {
        while let tab = tabView.tabViewItems.first {
            tabView.removeTabViewItem(tab)
        }

        generalTab = createGeneralTab()
        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = L("settings.tab.general")
        generalItem.view = generalTab
        tabView.addTabViewItem(generalItem)

        monitorTab = createMonitorTab()
        let monitorItem = NSTabViewItem(identifier: "monitor")
        monitorItem.label = L("settings.tab.monitor")
        monitorItem.view = monitorTab
        tabView.addTabViewItem(monitorItem)

        clipboardTab = createClipboardTab()
        let clipboardItem = NSTabViewItem(identifier: "clipboard")
        clipboardItem.label = L("settings.tab.clipboard")
        clipboardItem.view = clipboardTab
        tabView.addTabViewItem(clipboardItem)

        readlaterTab = createReadLaterTab()
        let readlaterItem = NSTabViewItem(identifier: "readlater")
        readlaterItem.label = L("settings.tab.readlater")
        readlaterItem.view = readlaterTab
        tabView.addTabViewItem(readlaterItem)

        notesTab = createNotesTab()
        let notesItem = NSTabViewItem(identifier: "notes")
        notesItem.label = L("settings.tab.notes")
        notesItem.view = notesTab
        tabView.addTabViewItem(notesItem)

        advancedTab = createAdvancedTab()
        let advancedItem = NSTabViewItem(identifier: "advanced")
        advancedItem.label = L("settings.tab.advanced")
        advancedItem.view = advancedTab
        tabView.addTabViewItem(advancedItem)

        aboutTab = createAboutTab()
        let aboutItem = NSTabViewItem(identifier: "about")
        aboutItem.label = L("settings.tab.about")
        aboutItem.view = aboutTab
        tabView.addTabViewItem(aboutItem)
    }

    @objc private func statusBarThemeChanged(_ sender: NSPopUpButton) {
        let theme: String
        let title = sender.selectedItem?.title ?? ""
        if title == L("settings.statusbar.light") {
            theme = "light"
        } else if title == L("settings.statusbar.dark") {
            theme = "dark"
        } else if title == L("settings.statusbar.hidden") {
            theme = "hidden"
        } else {
            theme = "system"
        }
        UserDefaults.standard.set(theme, forKey: "statusBar.theme")
        (NSApp.delegate as? AppDelegate)?.updateStatusBarTheme(theme)
    }

    @objc private func groupByChanged(_ sender: NSPopUpButton) {
        let title = sender.title
        let groupBy: String
        if title == L("settings.groupBy.letter") {
            groupBy = "letter"
        } else if title == L("settings.groupBy.category") {
            groupBy = "category"
        } else {
            groupBy = "frequency"
        }
        UserDefaults.standard.set(groupBy, forKey: "launcher.groupBy")
    }

    @objc private func loginItemChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        (NSApp.delegate as? AppDelegate)?.updateLoginItemState(enabled: enabled)
    }

    /// Update Login Item checkbox state.
    func updateLoginItemState(enabled: Bool) {
        loginCheckbox?.state = enabled ? .on : .off
    }

    @objc private func dockIconChanged(_ sender: NSButton) {
        let showDock = sender.state == .on
        UserDefaults.standard.set(showDock, forKey: "showDockIcon")
        (NSApp.delegate as? AppDelegate)?.updateDockIconVisibility()
    }

    @objc private func monitorEnabledChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        (NSApp.delegate as? AppDelegate)?.updateMonitorState(enabled: enabled)
    }

    /// Update Monitor checkbox state.
    func updateMonitorState(enabled: Bool) {
        monitorEnabledCheckbox?.state = enabled ? .on : .off
    }

    @objc private func cpuModuleChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "status.cpu.enabled")
        if enabled {
            StatusItemController.shared.enableModule("cpu")
        } else {
            StatusItemController.shared.disableModule("cpu")
        }
    }

    @objc private func memoryModuleChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "status.memory.enabled")
        if enabled {
            StatusItemController.shared.enableModule("memory")
        } else {
            StatusItemController.shared.disableModule("memory")
        }
    }

    @objc private func memoryBarColorChanged(_ sender: NSPopUpButton) {
        // Use representedObject (original English name) for storage
        guard let colorName = sender.selectedItem?.representedObject as? String ?? sender.selectedItem?.title else { return }
        // Find memory module and update its color
        if let memoryModule = StatusItemController.shared.modules.first(where: {
            $0.identifier == "memory"
        }) as? MemoryModule {
            memoryModule.setBarColor(colorName)
        }
    }

    @objc private func networkModuleChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "status.network.enabled")
        if enabled {
            StatusItemController.shared.enableModule("network")
        } else {
            StatusItemController.shared.disableModule("network")
        }
    }

    @objc private func diskModuleChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "status.disk.enabled")
        if enabled {
            StatusItemController.shared.enableModule("disk")
        } else {
            StatusItemController.shared.disableModule("disk")
        }
    }

    @objc private func gpuModuleChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "status.gpu.enabled")
        if enabled {
            StatusItemController.shared.enableModule("gpu")
        } else {
            StatusItemController.shared.disableModule("gpu")
        }
    }

    @objc private func sensorModuleChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "status.sensor.enabled")
        if enabled {
            StatusItemController.shared.enableModule("sensor")
        } else {
            StatusItemController.shared.disableModule("sensor")
        }
    }

    @objc private func contentIndexChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "index.fileContent")
    }

    @objc private func updateFrequencyChanged(_ sender: NSPopUpButton) {
        let frequency =
            UpdateManager.CheckFrequency.allCases.first { $0.displayName == sender.title }
            ?? .weekly
        UpdateManager.shared.checkFrequency = frequency
    }

    @objc private func checkForUpdatesNow() {
        UpdateManager.shared.checkForUpdates()
    }

    @objc private func checkPermissions() {
        showPermissionsStatus()
    }

    private func showPermissionsStatus() {
        let alert = NSAlert()
        alert.messageText = L("permissions.status.title")
        alert.alertStyle = .informational
        alert.addButton(withTitle: L("permissions.status.close"))

        // Check permissions
        let hasAccessibility = PermissionManager.shared.hasAccessibilityPermission()

        // Check automation permissions for running browsers
        let browserPermissions = PermissionManager.shared.checkAllBrowserAutomationPermissions()

        // Build status text
        var statusText = ""
        if hasAccessibility && browserPermissions.contains(where: { $0.hasPermission }) {
            statusText = L("permissions.status.allGranted")
        } else if hasAccessibility {
            statusText = L("permissions.status.clickToGrant")
        } else {
            statusText = L("permissions.status.clickToGrant")
        }
        alert.informativeText = statusText

        // Calculate container height based on browser count
        let baseHeight: CGFloat = 60
        let browserHeight: CGFloat = 30
        let containerHeight = baseHeight + CGFloat(browserPermissions.count) * browserHeight + 20
        let containerView = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: containerHeight))

        // Accessibility permission
        let accessibilityIcon = NSImageView(
            frame: NSRect(x: 10, y: containerHeight - 30, width: 20, height: 20))
        accessibilityIcon.image = NSImage(
            named: hasAccessibility ? NSImage.statusAvailableName : NSImage.statusUnavailableName)
        containerView.addSubview(accessibilityIcon)

        let accessibilityLabel = NSTextField(labelWithString: L("permissions.status.accessibility"))
        accessibilityLabel.frame = NSRect(x: 35, y: containerHeight - 30, width: 170, height: 20)
        containerView.addSubview(accessibilityLabel)

        if !hasAccessibility {
            let accessibilityButton = NSButton(
                frame: NSRect(x: 270, y: containerHeight - 32, width: 100, height: 24))
            accessibilityButton.title = L("permissions.status.grant")
            accessibilityButton.bezelStyle = .rounded
            accessibilityButton.target = self
            accessibilityButton.action = #selector(grantAccessibilityPermission)
            containerView.addSubview(accessibilityButton)
        }

        // Automation permissions header
        let automationHeader = NSTextField(labelWithString: L("permissions.status.automation"))
        automationHeader.frame = NSRect(x: 10, y: containerHeight - 55, width: 200, height: 20)
        automationHeader.font = .boldSystemFont(ofSize: 12)
        containerView.addSubview(automationHeader)

        // Automation permission - show browser list
        var yOffset = containerHeight - 80
        for (name, hasPermission) in browserPermissions {
            let browserIcon = NSImageView(frame: NSRect(x: 25, y: yOffset, width: 16, height: 16))
            browserIcon.image = NSImage(
                named: hasPermission ? NSImage.statusAvailableName : NSImage.statusUnavailableName)
            containerView.addSubview(browserIcon)

            let browserLabel = NSTextField(labelWithString: name)
            browserLabel.frame = NSRect(x: 45, y: yOffset, width: 150, height: 18)
            containerView.addSubview(browserLabel)

            if !hasPermission {
                let grantButton = NSButton(
                    frame: NSRect(x: 270, y: yOffset - 2, width: 100, height: 24))
                grantButton.title = L("permissions.status.grant")
                grantButton.bezelStyle = .rounded
                grantButton.target = self
                grantButton.action = #selector(grantBrowserAutomationPermission(_:))
                browserGrantButtons[grantButton] = name
                containerView.addSubview(grantButton)
            }

            yOffset -= 28
        }

        // Open Automation Settings button
        let openSettingsButton = NSButton(frame: NSRect(x: 10, y: 5, width: 180, height: 24))
        openSettingsButton.title = L("permissions.status.openAutomationSettings")
        openSettingsButton.bezelStyle = .rounded
        openSettingsButton.target = self
        openSettingsButton.action = #selector(openAutomationSettings)
        containerView.addSubview(openSettingsButton)

        // Reset permissions button
        let resetButton = NSButton(frame: NSRect(x: 200, y: 5, width: 170, height: 24))
        resetButton.title = L("permissions.status.resetAutomation")
        resetButton.bezelStyle = .rounded
        resetButton.target = self
        resetButton.action = #selector(resetAutomationPermissions)
        containerView.addSubview(resetButton)

        alert.accessoryView = containerView
        alert.runModal()
    }

    @objc private func grantBrowserAutomationPermission(_ sender: NSButton) {
        guard let browserName = browserGrantButtons[sender] else { return }

        // Get bundle ID for browser
        let bundleId: String
        switch browserName {
        case "Safari":
            bundleId = "com.apple.Safari"
        case "Google Chrome":
            bundleId = "com.google.Chrome"
        case "Microsoft Edge":
            bundleId = "com.microsoft.edgemac"
        case "Arc":
            bundleId = "company.thebrowser.Browser"
        default:
            return
        }

        // Request automation permission
        PermissionManager.shared.requestAutomationPermission(for: bundleId) { [weak self] success in
            DispatchQueue.main.async {
                // Refresh the permissions dialog
                self?.showPermissionsStatus()
            }
        }
    }

    @objc private func openAutomationSettings() {
        PermissionManager.shared.openAutomationSettings()
    }

    @objc private func resetAutomationPermissions() {
        PermissionManager.shared.resetAppleEventsPermission {
            DispatchQueue.main.async {
                // Refresh the permissions dialog after reset
                self.showPermissionsStatus()
            }
        }
    }

    @objc private func grantAccessibilityPermission() {
        _ = AXIsProcessTrustedWithOptions(
            [
                kAXTrustedCheckOptionPrompt.takeRetainedValue(): true
            ] as CFDictionary)
    }

    @objc private func opacityChanged(_ sender: NSSlider) {
        AppearanceSettings.opacity = CGFloat(sender.doubleValue)
        AppearanceSettings.save()
        opacityValueLabel?.stringValue = "\(Int(sender.doubleValue * 100))%"
    }

    @objc private func cornerRadiusChanged(_ sender: NSSlider) {
        AppearanceSettings.cornerRadius = CGFloat(sender.doubleValue)
        AppearanceSettings.save()
        cornerRadiusValueLabel?.stringValue = "\(Int(sender.doubleValue))"
    }

    @objc private func darkModeIconEnabledChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        UserDefaults.standard.set(enabled, forKey: "appearance.darkModeIconEnabled")
        AppearanceSettings.darkModeIconEnabled = enabled
        brightnessSlider?.isEnabled = enabled
        saturationSlider?.isEnabled = enabled
        LaunchItem.clearIconCache()
    }

    @objc private func iconBrightnessChanged(_ sender: NSSlider) {
        AppearanceSettings.iconBrightness = Float(sender.doubleValue)
        AppearanceSettings.save()
        LaunchItem.clearIconCache()  // Clear cache to apply new settings
        iconBrightnessValueLabel?.stringValue = "\(Int((1 + sender.doubleValue) * 100))%"
    }

    @objc private func iconSaturationChanged(_ sender: NSSlider) {
        AppearanceSettings.iconSaturation = Float(sender.doubleValue)
        AppearanceSettings.save()
        LaunchItem.clearIconCache()  // Clear cache to apply new settings
        iconSaturationValueLabel?.stringValue = "\(Int(sender.doubleValue * 100))%"
    }

    @objc private func themeChanged(_ sender: NSPopUpButton) {
        let theme: String
        switch sender.indexOfSelectedItem {
        case 1: theme = "light"
        case 2: theme = "dark"
        default: theme = "system"
        }
        UserDefaults.standard.set(theme, forKey: "app.theme")
        applyTheme(theme)
    }

    private func applyTheme(_ theme: String) {
        let appearance: NSAppearance?
        switch theme {
        case "light":
            appearance = NSAppearance(named: .aqua)
        case "dark":
            appearance = NSAppearance(named: .darkAqua)
        default:
            appearance = nil  // System default
        }
        NSApp.appearance = appearance
    }

    private func generalTabSubview(withIdentifier id: String) -> NSView? {
        return generalTab.subviews.first { $0.identifier?.rawValue == id }
    }

    private func clipboardHotkeyChanged(recorder: HotkeyRecorderButton) {
        UserDefaults.standard.set(Int(recorder.keyCode), forKey: "clipboard.hotkey.keyCode")
        UserDefaults.standard.set(
            Int(recorder.modifiers.rawValue), forKey: "clipboard.hotkey.modifiers")
        (NSApp.delegate as? AppDelegate)?.updateClipboardHotkey(
            keyCode: recorder.keyCode, modifiers: recorder.modifiers)
    }

    @objc private func clipboardEnabledChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        (NSApp.delegate as? AppDelegate)?.updateClipboardState(enabled: enabled)
    }

    /// Update Clipboard checkbox state.
    func updateClipboardState(enabled: Bool) {
        clipboardEnabledCheckbox?.state = enabled ? .on : .off
    }

    @objc private func clearClipboardHistory() {
        let alert = NSAlert()
        alert.messageText = "Clear Clipboard History?"
        alert.informativeText = "This will delete all clipboard entries."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            ClipboardManager.shared.db.clearClipboard()
            // Notify clipboard panel to refresh
            NotificationCenter.default.post(name: .clipboardChanged, object: nil)
        }
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/J-Liu/Keystarter") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func showLicense() {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 350))
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

        let licenseText = """
            GNU AFFERO GENERAL PUBLIC LICENSE
            Version 3, 19 November 2007

            Copyright (C) 2007 Free Software Foundation, Inc.
            Copyright (C) 2026 Jia Liu

            This program is free software: you can redistribute it and/or modify
            it under the terms of the GNU Affero General Public License as published
            by the Free Software Foundation, either version 3 of the License, or
            (at your option) any later version.

            This program is distributed in the hope that it will be useful,
            but WITHOUT ANY WARRANTY; without even the implied warranty of
            MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
            GNU Affero General Public License for more details.

            Full license text:
            https://github.com/J-Liu/Keystarter/blob/main/LICENSE
            """

        let attributedString = NSMutableAttributedString(
            string: licenseText,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
                .foregroundColor: NSColor.textColor
            ])

        let urlRange = (licenseText as NSString).range(
            of: "https://github.com/J-Liu/Keystarter/blob/main/LICENSE")
        attributedString.addAttribute(
            .link, value: "https://github.com/J-Liu/Keystarter/blob/main/LICENSE", range: urlRange)
        attributedString.addAttribute(.foregroundColor, value: NSColor.linkColor, range: urlRange)

        textView.textStorage?.setAttributedString(attributedString)
        textView.textContainerInset = NSSize(width: 8, height: 8)

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 500, height: 370))
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder

        let alert = NSAlert()
        alert.messageText = L("settings.about.license")
        alert.accessoryView = scrollView
        alert.addButton(withTitle: L("alert.ok"))
        alert.beginSheetModal(for: self)
    }

    @objc private func showNotice() {
        let notice = """
            Keystarter - Lightweight, open-source macOS system utility.
            Local-first, AI optional.
            Launcher + Status bar monitor + Clipboard history.
            Copyright 2026 Jia Liu

            This product includes software developed by Jia Liu.

            The original Keystarter project and its contributors must be credited
            in any redistribution or derivative work. This attribution notice must
            be retained in all copies or substantial portions of the software.
            """

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 480, height: 200))
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = .systemFont(ofSize: 13, weight: .regular)
        textView.string = notice
        textView.textContainerInset = NSSize(width: 8, height: 8)

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 500, height: 220))
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder

        let alert = NSAlert()
        alert.messageText = L("settings.about.notice")
        alert.accessoryView = scrollView
        alert.addButton(withTitle: L("alert.ok"))
        alert.beginSheetModal(for: self)
    }

    func selectTab(withIdentifier identifier: String) {
        tabView.selectTabViewItem(withIdentifier: identifier)
    }

    // MARK: - NSTabViewDelegate

    func tabView(_ tabView: NSTabView, shouldSelect tabViewItem: NSTabViewItem?) -> Bool {
        // Clear focus when switching tabs
        makeFirstResponder(nil)
        return true
    }

    // MARK: - NSTextFieldDelegate

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let textField = obj.object as? NSTextField else { return }

        if textField == maxCountField {
            if let value = Int(textField.stringValue), value > 0 {
                UserDefaults.standard.set(value, forKey: "clipboard.maxCount")
            } else {
                // Restore valid value
                let current = UserDefaults.standard.integer(forKey: "clipboard.maxCount")
                textField.stringValue = current > 0 ? String(current) : "500"
            }
        } else if textField == maxDaysField {
            if let value = Int(textField.stringValue), value >= 0 {
                UserDefaults.standard.set(value, forKey: "clipboard.maxDays")
            } else {
                // Restore valid value
                let current = UserDefaults.standard.integer(forKey: "clipboard.maxDays")
                textField.stringValue = current > 0 ? String(current) : "30"
            }
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector)
        -> Bool
    {
        // Handle Enter key - clear focus to apply changes
        if commandSelector == #selector(insertNewline(_:)) {
            makeFirstResponder(nil)
            return true
        }
        return false
    }
}

// MARK: - NSTableViewDelegate / NSTableViewDataSource

extension SettingsWindow: NSTableViewDelegate, NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int {
        switch tableView.identifier?.rawValue {
        case "ignoredAppsTable":
            return HiddenAppsManager.shared.getAllHidden().count
        default:
            return 0
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        switch tableView.identifier?.rawValue {
        case "ignoredAppsTable":
            let ignoredApps = HiddenAppsManager.shared.getAllHidden()
            guard row < ignoredApps.count else { return nil }

            let path = ignoredApps[row]
            let name = HiddenAppsManager.shared.appName(from: path)

            // Create custom cell with icon
            let cellIdentifier = NSUserInterfaceItemIdentifier("appCell")

            // Create container view
            let container = NSView()
            container.identifier = cellIdentifier

            // App icon
            let iconView = NSImageView()
            if let appIcon = NSWorkspace.shared.icon(forFile: path) as NSImage? {
                iconView.image = appIcon
            }
            iconView.frame = NSRect(x: 2, y: 2, width: 24, height: 24)
            container.addSubview(iconView)

            // App name
            let label = NSTextField(labelWithString: name)
            label.font = .systemFont(ofSize: 13)
            label.frame = NSRect(x: 30, y: 4, width: 340, height: 18)
            label.lineBreakMode = .byTruncatingTail
            container.addSubview(label)

            container.toolTip = path
            return container

        default:
            return nil
        }
    }
}

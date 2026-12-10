// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// Manages window switching functionality.
/// Brings the activated window to front when switching apps via Cmd+Tab.
final class WindowSwitcherManager {

    static let shared = WindowSwitcherManager()

    private var isActive = false
    private var observer: NSObjectProtocol?
    private var lastActiveApp: NSRunningApplication?

    private init() {}

    /// Start monitoring for app activation changes.
    func start() {
        guard !isActive else { return }
        isActive = true

        // Use block-based observer for reliable removal
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.appDidActivate(notification)
        }
    }

    /// Stop monitoring.
    func stop() {
        guard isActive else { return }
        isActive = false

        if let observer = observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            self.observer = nil
        }
    }

    private func appDidActivate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }

        // Skip if this is our own app
        guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }

        // Activate the app with all options to bring windows to front
        _ = app.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])

        lastActiveApp = app
    }
}
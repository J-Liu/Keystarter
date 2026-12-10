// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// Manages window switching functionality.
/// Brings the activated window to front when switching apps via Cmd+Tab.
final class WindowSwitcherManager {

    static let shared = WindowSwitcherManager()

    private var isActive = false
    private var lastActiveApp: NSRunningApplication?

    private init() {}

    /// Start monitoring for app activation changes.
    func start() {
        guard !isActive else { return }
        isActive = true

        // Monitor app activation changes
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    /// Stop monitoring.
    func stop() {
        guard isActive else { return }
        isActive = false

        NSWorkspace.shared.notificationCenter.removeObserver(
            self,
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
    }

    @objc private func appDidActivate(_ notification: Notification) {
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
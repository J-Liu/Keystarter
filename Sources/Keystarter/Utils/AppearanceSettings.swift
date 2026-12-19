// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

/// User-configurable appearance settings.
enum AppearanceSettings {

    static var windowWidth: CGFloat = 800
    static var windowHeight: CGFloat = 400
    static var cornerRadius: CGFloat = 12
    static var opacity: CGFloat = 0.95  // 0.0 - 1.0

    // Dark mode icon adjustment
    static var darkModeIconEnabled: Bool = false  // Default disabled
    static var iconBrightness: Float = -0.15  // -0.5 to 0.5, default -0.15 (85% brightness)
    static var iconSaturation: Float = 0.9    // 0.0 to 2.0, default 0.9 (90%)

    /// Visual effect material.
    enum Material: String, CaseIterable {
        case hudWindow = "hudWindow"
        case popover = "popover"
        case menu = "menu"
        case titlebar = "titlebar"
        case ultraDark = "ultraDark"

        var nsMaterial: NSVisualEffectView.Material {
            switch self {
            case .hudWindow: return .hudWindow
            case .popover: return .popover
            case .menu: return .menu
            case .titlebar: return .titlebar
            case .ultraDark: return .underWindowBackground
            }
        }
    }

    static var material: Material = .hudWindow

    /// Load settings from UserDefaults.
    static func load() {
        let defaults = UserDefaults.standard
        cornerRadius = CGFloat(defaults.float(forKey: "appearance.cornerRadius"))
        if cornerRadius == 0 { cornerRadius = 12 }

        opacity = CGFloat(defaults.float(forKey: "appearance.opacity"))
        if opacity == 0 { opacity = 0.95 }

        if let materialName = defaults.string(forKey: "appearance.material"),
           let mat = Material(rawValue: materialName) {
            material = mat
        }

        // Dark mode icon adjustment
        darkModeIconEnabled = defaults.bool(forKey: "appearance.darkModeIconEnabled")

        iconBrightness = defaults.float(forKey: "appearance.iconBrightness")
        if iconBrightness == 0 { iconBrightness = -0.15 }

        iconSaturation = defaults.float(forKey: "appearance.iconSaturation")
        if iconSaturation == 0 { iconSaturation = 0.9 }
    }

    /// Save settings to UserDefaults.
    static func save() {
        let defaults = UserDefaults.standard
        defaults.set(Float(cornerRadius), forKey: "appearance.cornerRadius")
        defaults.set(Float(opacity), forKey: "appearance.opacity")
        defaults.set(material.rawValue, forKey: "appearance.material")
        defaults.set(darkModeIconEnabled, forKey: "appearance.darkModeIconEnabled")
        defaults.set(iconBrightness, forKey: "appearance.iconBrightness")
        defaults.set(iconSaturation, forKey: "appearance.iconSaturation")
    }
}
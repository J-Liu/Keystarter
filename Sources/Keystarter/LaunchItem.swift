// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit

struct LaunchItem {

    // Disk-persisted cache for dark mode adjusted icons
    private static var memoryCache: [String: NSImage] = [:]
    private static var cacheLock = NSLock()
    private static let cacheDirectory: URL = {
        let dir = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support/Keystarter/iconCache")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    enum ItemType {
        case application
        case command
        case file
        case folder
        case bookmark
        case history
        case clipboard
    }

    let name: String
    let path: String
    let type: ItemType
    let category: String?
    /// Optional identifier for plugin items.
    let identifier: String?

    init(
        name: String, path: String, type: ItemType, category: String? = nil,
        identifier: String? = nil,
        pluginAction: (() -> Void)? = nil, pluginIcon: NSImage? = nil, detailText: String? = nil
    ) {
        self.name = name
        self.path = path
        self.type = type
        self.category = category
        self.identifier = identifier
        self.pluginAction = pluginAction
        self.pluginIcon = pluginIcon
        self.detailText = detailText
    }

    /// Optional action for plugin results. If set, overrides default execute().
    var pluginAction: (() -> Void)?
    /// Optional icon for plugin results.
    var pluginIcon: NSImage?
    /// Optional detail text for preview panel.
    var detailText: String?

    var icon: NSImage? {
        if let pluginIcon = pluginIcon { return pluginIcon }
        switch type {
        case .application:
            return Self.getCachedIcon(for: path)
        case .file:
            return NSImage(systemSymbolName: "doc", accessibilityDescription: nil)
        case .folder:
            return NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        case .command:
            return NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
        case .bookmark, .history:
            return NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        case .clipboard:
            return NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil)
        }
    }

    /// Get cached icon, processing only once per path in dark mode.
    private static func getCachedIcon(for path: String) -> NSImage {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        // In light mode, return original icon directly
        guard isDark else {
            return NSWorkspace.shared.icon(forFile: path)
        }

        // If dark mode icon adjustment is disabled, return original directly
        guard AppearanceSettings.darkModeIconEnabled else {
            return NSWorkspace.shared.icon(forFile: path)
        }

        // If settings are at default (no change needed), return original directly
        if AppearanceSettings.iconBrightness == 0 && AppearanceSettings.iconSaturation == 1.0 {
            return NSWorkspace.shared.icon(forFile: path)
        }

        // Generate cache key: path hash + settings hash (so settings change invalidates cache)
        let settingsHash = "\(AppearanceSettings.iconBrightness)_\(AppearanceSettings.iconSaturation)"
        let cacheKey = path.data(using: .utf8)?.base64EncodedString() ?? path
        let fullKey = cacheKey + "_" + settingsHash

        // Check memory cache first
        cacheLock.lock()
        if let cached = memoryCache[fullKey] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        // Check disk cache
        let cacheFile = cacheDirectory.appendingPathComponent(fullKey.replacingOccurrences(of: "/", with: "_") + ".png")
        if let data = try? Data(contentsOf: cacheFile),
           let image = NSImage(data: data) {
            cacheLock.lock()
            memoryCache[fullKey] = image
            cacheLock.unlock()
            return image
        }

        // Process and cache
        let original = NSWorkspace.shared.icon(forFile: path)
        let adjusted = adjustForDarkMode(original)

        // Save to memory cache
        cacheLock.lock()
        memoryCache[fullKey] = adjusted
        cacheLock.unlock()

        // Save to disk cache (async)
        DispatchQueue.global(qos: .utility).async {
            if let tiffData = adjusted.tiffRepresentation,
               let bitmap = NSBitmapImageRep(data: tiffData),
               let pngData = bitmap.representation(using: .png, properties: [:]) {
                try? pngData.write(to: cacheFile)
            }
        }

        return adjusted
    }

    /// Adjust image for dark mode: reduce brightness and saturation for comfort.
    private static func adjustForDarkMode(_ image: NSImage) -> NSImage {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return image
        }

        let ciImage = CIImage(cgImage: cgImage)

        // Use settings for brightness and saturation adjustment
        guard let filter = CIFilter(name: "CIColorControls") else { return image }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(AppearanceSettings.iconBrightness, forKey: kCIInputBrightnessKey)
        filter.setValue(AppearanceSettings.iconSaturation, forKey: kCIInputSaturationKey)

        guard let output = filter.outputImage else { return image }

        let context = CIContext()
        guard let resultCG = context.createCGImage(output, from: output.extent) else {
            return image
        }

        return NSImage(cgImage: resultCG, size: image.size)
    }

    /// Clear the icon cache (call when settings change).
    static func clearIconCache() {
        cacheLock.lock()
        memoryCache.removeAll()
        cacheLock.unlock()

        // Clear disk cache
        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    func execute() {
        if let pluginAction = pluginAction {
            pluginAction()
            return
        }
        switch type {
        case .application, .file, .folder:
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case .command:
            break
        case .bookmark, .history:
            if let url = URL(string: path) {
                NSWorkspace.shared.open(url)
            }
        case .clipboard:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(path, forType: .string)
        }
    }

    /// Show in Finder instead of opening.
    func showInFinder() {
        switch type {
        case .application, .file, .folder:
            NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
        case .bookmark, .history:
            if let url = URL(string: path) {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }
}

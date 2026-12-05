// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import AppKit
import CommonCrypto

extension Notification.Name {
    static let clipboardChanged = Notification.Name("clipboardChanged")
}

/// Monitors clipboard changes and stores history.
final class ClipboardManager {

    static let shared = ClipboardManager()
    let db = ClipboardDatabase()

    private var timer: Timer?
    private var lastChangeCount: Int = 0

    /// Start monitoring clipboard.
    func start() {
        lastChangeCount = NSPasteboard.general.changeCount
        log("ClipboardManager started, initial count: \(lastChangeCount)")

        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.checkClipboard()
        }
    }

    private func log(_ message: String) {
        guard LogSettings.shared.clipboardLogEnabled else { return }
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] \(message)\n"
        let path = LogSettings.shared.clipboardLogPath
        if let handle = try? FileHandle(forWritingTo: URL(fileURLWithPath: path)) {
            handle.seekToEndOfFile()
            handle.write(line.data(using: .utf8)!)
            handle.closeFile()
        } else {
            try? line.write(to: URL(fileURLWithPath: path), atomically: true, encoding: .utf8)
        }
    }

    /// Stop monitoring.
    func stop() {
        timer?.invalidate()
        timer = nil
        log("ClipboardManager stopped")
    }

    private func checkClipboard() {
        let currentCount = NSPasteboard.general.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount
        log("Change detected: \(currentCount)")
        processClipboard()
    }

    private func processClipboard() {
        let pasteboard = NSPasteboard.general

        // Skip concealed content (passwords)
        if pasteboard.types?.contains(.init(rawValue: "org.nspasteboard.ConcealedType")) == true {
            log("Skipping concealed content")
            return
        }

        // Check for image data first (before text)
        if let image = NSImage(pasteboard: pasteboard) {
            log("Image found in pasteboard")
            // Process image in background to avoid blocking UI
            DispatchQueue.global(qos: .background).async { [weak self] in
                guard let tiffData = image.tiffRepresentation,
                      let bitmap = NSBitmapImageRep(data: tiffData),
                      let pngData = bitmap.representation(using: .png, properties: [:]) else {
                    self?.log("Failed to convert image to PNG")
                    return
                }
                self?.saveImage(pngData)
            }
            return
        }

        // Then text
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            log("Text found: \(text.prefix(50))...")
            let hash = sha256(text)
            let inserted = db.insertOrUpdate(type: "text", content: text, hash: hash)
            log("Inserted: \(inserted), hash: \(hash.prefix(8))")
            if inserted {
                NotificationCenter.default.post(name: .clipboardChanged, object: nil)
            }
            return
        }

        // Check for file URLs (e.g., when copying files in Finder, Zed, etc.)
        if let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !fileURLs.isEmpty {
            log("File URLs found: \(fileURLs.count)")
            for url in fileURLs {
                let filename = url.lastPathComponent
                log("File URL: \(filename)")
                let hash = sha256(filename)
                let inserted = db.insertOrUpdate(type: "text", content: filename, hash: hash)
                log("Inserted file: \(inserted), hash: \(hash.prefix(8))")
                if inserted {
                    NotificationCenter.default.post(name: .clipboardChanged, object: nil)
                }
            }
            return
        }
    }

    private func saveImage(_ data: Data) {
        let dir = NSHomeDirectory() + "/Library/Application Support/Keystarter/clipboard"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let filename = UUID().uuidString + ".png"
        let path = dir + "/" + filename
        try? data.write(to: URL(fileURLWithPath: path))
        let hash = sha256(data)
        let inserted = db.insertOrUpdate(type: "image", content: path, hash: hash)
        log("Image saved: \(filename), inserted: \(inserted)")
        if inserted {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .clipboardChanged, object: nil)
            }
        }
    }

    private func sha256(_ string: String) -> String {
        sha256(Data(string.utf8))
    }

    private func sha256(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        _ = data.withUnsafeBytes { ptr in
            CC_SHA256(ptr.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
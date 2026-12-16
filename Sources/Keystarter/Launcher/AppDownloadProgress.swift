// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import Foundation
import AppKit

/// Tracks download/installation progress for apps in the Applications folder.
/// Installation phases: Download (0-80%) -> Verification (80-90%) -> Installation (90-100%)
final class AppDownloadProgress {
    static let shared = AppDownloadProgress()
    
    struct DownloadInfo {
        let appPath: String
        var progress: Double // 0.0 - 1.0
        var phase: InstallPhase
        let startTime: Date
    }
    
    enum InstallPhase {
        case downloading    // 0-80%
        case verifying      // 80-90%
        case installing     // 90-99%
        case completed      // 100%
    }
    
    private var downloads: [String: DownloadInfo] = [:]
    private let lock = NSLock()
    private var fileSystemSources: [DispatchSourceFileSystemObject] = []
    private var progressCallback: ((String, Double) -> Void)?
    private var dockUpdateCallback: ((Double) -> Void)?
    
    private init() {
        startMonitoring()
    }
    
    /// Set callback for progress updates
    func setProgressCallback(_ callback: @escaping (String, Double) -> Void) {
        lock.lock()
        progressCallback = callback
        lock.unlock()
    }
    
    /// Set callback for dock icon updates
    func setDockUpdateCallback(_ callback: @escaping (Double) -> Void) {
        lock.lock()
        dockUpdateCallback = callback
        lock.unlock()
    }
    
    /// Get progress for a specific app path
    func getProgress(for appPath: String) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        return downloads[appPath]?.progress
    }
    
    /// Get phase for a specific app path
    func getPhase(for appPath: String) -> InstallPhase? {
        lock.lock()
        defer { lock.unlock() }
        return downloads[appPath]?.phase
    }
    
    /// Check if an app is currently being downloaded/installed
    func isDownloading(appPath: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let info = downloads[appPath] else { return false }
        return info.phase != .completed
    }
    
    /// Manually set progress (for external download managers)
    func setProgress(_ progress: Double, for appPath: String, phase: InstallPhase = .downloading) {
        lock.lock()
        defer { lock.unlock() }
        
        if progress >= 1.0 || phase == .completed {
            downloads.removeValue(forKey: appPath)
            progressCallback?(appPath, 1.0)
            updateDockProgress()
        } else if var info = downloads[appPath] {
            info.progress = progress
            info.phase = phase
            downloads[appPath] = info
            progressCallback?(appPath, progress)
            updateDockProgress()
        } else {
            downloads[appPath] = DownloadInfo(appPath: appPath, progress: progress, phase: phase, startTime: Date())
            progressCallback?(appPath, progress)
            updateDockProgress()
        }
    }
    
    /// Start downloading an app (called when download begins)
    func startDownload(appPath: String) {
        lock.lock()
        defer { lock.unlock() }
        
        downloads[appPath] = DownloadInfo(appPath: appPath, progress: 0, phase: .downloading, startTime: Date())
        updateDockProgress()
    }
    
    /// Complete download (called when installation finishes)
    func completeDownload(appPath: String) {
        lock.lock()
        downloads.removeValue(forKey: appPath)
        progressCallback?(appPath, 1.0)
        updateDockProgress()
        lock.unlock()
    }
    
    /// Get all currently downloading apps
    func getAllDownloadingApps() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return downloads.filter { $0.value.phase != .completed }.map { $0.key }
    }
    
    /// Get overall download progress (for dock icon)
    func getOverallProgress() -> Double? {
        lock.lock()
        defer { lock.unlock() }
        
        let activeDownloads = downloads.filter { $0.value.phase != .completed }
        guard !activeDownloads.isEmpty else { return nil }
        
        return activeDownloads.values.map { $0.progress }.reduce(0, +) / Double(activeDownloads.count)
    }
    
    // MARK: - File System Monitoring
    
    private func startMonitoring() {
        NSLog("[AppDownloadProgress] Starting monitoring...")
        
        // Monitor /Applications for .download and .isInbound files
        let appDirs = [
            "/Applications",
            NSHomeDirectory() + "/Applications"
        ]
        
        for dir in appDirs {
            NSLog("[AppDownloadProgress] Monitoring directory: \(dir)")
            monitorDirectory(dir)
        }
        
        // Initial scan for existing downloads
        scanForDownloads()
        NSLog("[AppDownloadProgress] Initial scan complete")
    }
    
    private func monitorDirectory(_ path: String) {
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: DispatchQueue.global(qos: .utility)
        )
        
        source.setEventHandler { [weak self] in
            self?.scanForDownloads()
        }
        
        source.setCancelHandler {
            Darwin.close(fd)
        }
        
        source.resume()
        fileSystemSources.append(source)
    }
    
    private func scanForDownloads() {
        let fileManager = FileManager.default
        let appDirs = [
            "/Applications",
            NSHomeDirectory() + "/Applications"
        ]
        
        var activeDownloads: Set<String> = []
        
        for dir in appDirs {
            guard let contents = try? fileManager.contentsOfDirectory(atPath: dir) else {
                NSLog("[AppDownloadProgress] Cannot read directory: \(dir)")
                continue
            }
            
            // Log all files that might be download-related
            for item in contents {
                if item.hasSuffix(".download") || item.hasSuffix(".isInbound") || item.hasSuffix(".partial") || item.hasSuffix(".downloading") || item.hasPrefix(".") || item.contains("Partial") {
                    NSLog("[AppDownloadProgress] Found potential download file: \(item)")
                }
            }
            
            for item in contents {
                let fullPath = dir + "/" + item
                
                // Check for .download suffix (App Store downloads) - Phase: Downloading
                if item.hasSuffix(".download") || item.hasSuffix(".app.download") {
                    NSLog("[AppDownloadProgress] Detected .download file: \(item)")
                    let targetAppPath = dir + "/" + item.replacingOccurrences(of: ".download", with: "")
                    
                    // Calculate progress from file size (0-80% for download phase)
                    if let attrs = try? fileManager.attributesOfItem(atPath: fullPath),
                       let totalSize = attrs[.size] as? Int64 {
                        let downloadProgress = estimateProgress(for: fullPath, currentSize: totalSize)
                        let overallProgress = downloadProgress * 0.8 // Download is 0-80%
                        
                        NSLog("[AppDownloadProgress] Download progress: \(Int(overallProgress * 100))% for \(targetAppPath)")
                        
                        lock.lock()
                        downloads[targetAppPath] = DownloadInfo(appPath: targetAppPath, progress: overallProgress, phase: .downloading, startTime: Date())
                        progressCallback?(targetAppPath, overallProgress)
                        lock.unlock()
                        
                        activeDownloads.insert(targetAppPath)
                    }
                }
                
                // Check for .partial or .downloading files (alternative download formats)
                if item.hasSuffix(".partial") || item.hasSuffix(".downloading") {
                    NSLog("[AppDownloadProgress] Detected partial/downloading file: \(item)")
                    // Extract app name (remove extension)
                    let baseName = item.components(separatedBy: ".").dropLast().joined(separator: ".")
                    let targetAppPath = dir + "/" + baseName
                    
                    if let attrs = try? fileManager.attributesOfItem(atPath: fullPath),
                       let totalSize = attrs[.size] as? Int64 {
                        let downloadProgress = estimateProgress(for: fullPath, currentSize: totalSize)
                        let overallProgress = downloadProgress * 0.8
                        
                        lock.lock()
                        downloads[targetAppPath] = DownloadInfo(appPath: targetAppPath, progress: overallProgress, phase: .downloading, startTime: Date())
                        progressCallback?(targetAppPath, overallProgress)
                        lock.unlock()
                        
                        activeDownloads.insert(targetAppPath)
                    }
                }
                
                // Check for .isInbound files (App Store) - Phase: Verifying/Installing
                if item.hasSuffix(".isInbound") {
                    NSLog("[AppDownloadProgress] Detected .isInbound file: \(item)")
                    let appName = item.replacingOccurrences(of: ".isInbound", with: "")
                    let targetAppPath = dir + "/" + appName + ".app"
                    
                    // Check if .app already exists (installation in progress)
                    let appExists = fileManager.fileExists(atPath: targetAppPath)
                    
                    lock.lock()
                    let phase: InstallPhase = appExists ? .installing : .verifying
                    let progress = appExists ? 0.95 : 0.85
                    
                    NSLog("[AppDownloadProgress] \(appExists ? "Installing" : "Verifying"): \(targetAppPath)")
                    
                    downloads[targetAppPath] = DownloadInfo(appPath: targetAppPath, progress: progress, phase: phase, startTime: Date())
                    progressCallback?(targetAppPath, progress)
                    lock.unlock()
                    
                    activeDownloads.insert(targetAppPath)
                }
                
                // Check for partial .app files (installation in progress)
                if item.hasSuffix(".app") && !item.contains(".download") {
                    // Check if this app has a corresponding .isInbound (meaning it's being installed)
                    let inboundPath = fullPath.replacingOccurrences(of: ".app", with: ".isInbound")
                    if fileManager.fileExists(atPath: inboundPath) {
                        lock.lock()
                        downloads[fullPath] = DownloadInfo(appPath: fullPath, progress: 0.95, phase: .installing, startTime: Date())
                        progressCallback?(fullPath, 0.95)
                        lock.unlock()
                        
                        activeDownloads.insert(fullPath)
                    }
                }
            }
        }
        
        // Remove downloads that are no longer active (app fully installed)
        lock.lock()
        let inactiveDownloads = Set(downloads.keys).subtracting(activeDownloads)
        for path in inactiveDownloads {
            // Check if app actually exists (completed installation)
            if fileManager.fileExists(atPath: path) {
                downloads[path] = DownloadInfo(appPath: path, progress: 1.0, phase: .completed, startTime: Date())
                progressCallback?(path, 1.0)
            } else {
                downloads.removeValue(forKey: path)
            }
        }
        updateDockProgress()
        lock.unlock()
        
        NSLog("[AppDownloadProgress] Active downloads: \(activeDownloads.count)")
    }
    
    private func updateDockProgress() {
        // This method may be called while holding the lock, so we use getOverallProgressInternal
        guard let overall = getOverallProgressInternal() else {
            dockUpdateCallback?(1.0) // No downloads, hide progress
            return
        }
        dockUpdateCallback?(overall)
    }
    
    /// Internal version that assumes lock is already held
    private func getOverallProgressInternal() -> Double? {
        let activeDownloads = downloads.filter { $0.value.phase != .completed }
        guard !activeDownloads.isEmpty else { return nil }
        return activeDownloads.values.map { $0.progress }.reduce(0, +) / Double(activeDownloads.count)
    }
    
    private func estimateProgress(for downloadPath: String, currentSize: Int64) -> Double {
        // Try to get expected size from extended attributes or use heuristics
        let typicalAppSize: Int64 = 200_000_000 // 200MB typical
        
        // Check if there's a .xattr with expected size
        if let expectedSize = getExpectedSize(downloadPath) {
            return min(1.0, Double(currentSize) / Double(expectedSize))
        }
        
        // Rough estimate: assume apps are between 50MB and 500MB
        return min(0.95, Double(currentSize) / Double(typicalAppSize))
    }
    
    private func getExpectedSize(_ path: String) -> Int64? {
        // Check for com.apple.installer.expected-size xattr
        let buffer = UnsafeMutablePointer<Int8>.allocate(capacity: 8)
        defer { buffer.deallocate() }
        
        let result = getxattr(path, "com.apple.installer.expected-size", buffer, 8, 0, 0)
        if result > 0 {
            return Int64(buffer.pointee)
        }
        return nil
    }
}
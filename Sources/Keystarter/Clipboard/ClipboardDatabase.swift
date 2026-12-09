// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import Foundation
import SQLite3

/// SQLite database for clipboard history.
final class ClipboardDatabase {

    private var db: OpaquePointer?
    private let lock = NSLock()

    init() {
        let home = NSHomeDirectory()
        let dir = home + "/Library/Application Support/Keystarter"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let dbPath = dir + "/clipboard.db"

        lock.lock()
        defer { lock.unlock() }
        if sqlite3_open(dbPath, &db) != SQLITE_OK {
            return
        }
        let sql = """
        CREATE TABLE IF NOT EXISTS clipboard (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            type TEXT NOT NULL,
            content TEXT NOT NULL,
            hash TEXT NOT NULL UNIQUE,
            created_at INTEGER NOT NULL
        );
        """
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    deinit {
        sqlite3_close(db)
    }

    func insertOrUpdate(type: String, content: String, hash: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        
        // Try INSERT OR IGNORE first
        let sql = "INSERT OR IGNORE INTO clipboard (type, content, hash, created_at) VALUES (?, ?, ?, ?);"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        sqlite3_bind_text(stmt, 1, (type as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 2, (content as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 3, (hash as NSString).utf8String, -1, nil)
        sqlite3_bind_int64(stmt, 4, Int64(Date().timeIntervalSince1970))
        sqlite3_step(stmt)
        let insertChanges = sqlite3_changes(db)
        sqlite3_finalize(stmt)
        
        // If row already exists (insert ignored), update timestamp to bump to top
        let updateSql = "UPDATE clipboard SET created_at = ? WHERE hash = ?;"
        guard sqlite3_prepare_v2(db, updateSql, -1, &stmt, nil) == SQLITE_OK else { return false }
        sqlite3_bind_int64(stmt, 1, Int64(Date().timeIntervalSince1970))
        sqlite3_bind_text(stmt, 2, (hash as NSString).utf8String, -1, nil)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)
        
        return insertChanges > 0 || true  // Always return true to trigger notification
    }

    func getClipboard(limit: Int = 30) -> [(id: Int64, type: String, content: String, createdAt: Date)] {
        lock.lock()
        defer { lock.unlock() }
        let sql = "SELECT id, type, content, created_at FROM clipboard ORDER BY created_at DESC LIMIT ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        sqlite3_bind_int(stmt, 1, Int32(limit))
        var results: [(Int64, String, String, Date)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let id = sqlite3_column_int64(stmt, 0)
            let type = String(cString: sqlite3_column_text(stmt, 1))
            let content = String(cString: sqlite3_column_text(stmt, 2))
            let createdAt = Date(timeIntervalSince1970: Double(sqlite3_column_int64(stmt, 3)))
            results.append((id, type, content, createdAt))
        }
        sqlite3_finalize(stmt)
        return results
    }

    func clearClipboard() {
        lock.lock()
        defer { lock.unlock() }

        // First, get all image file paths to delete
        let sql = "SELECT content FROM clipboard WHERE type = 'image';"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let content = sqlite3_column_text(stmt, 0) {
                    let path = String(cString: content)
                    try? FileManager.default.removeItem(atPath: path)
                }
            }
            sqlite3_finalize(stmt)
        }

        // Then delete all entries from database
        sqlite3_exec(db, "DELETE FROM clipboard;", nil, nil, nil)
    }

    func touchEntry(id: Int64) {
        lock.lock()
        defer { lock.unlock() }
        let sql = "UPDATE clipboard SET created_at = ? WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        sqlite3_bind_int64(stmt, 1, Int64(Date().timeIntervalSince1970))
        sqlite3_bind_int64(stmt, 2, id)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)
    }

    func search(_ query: String, limit: Int = 10) -> [(id: Int64, type: String, content: String, createdAt: Date)] {
        lock.lock()
        defer { lock.unlock() }
        let sql = "SELECT id, type, content, created_at FROM clipboard WHERE content LIKE ? ORDER BY created_at DESC LIMIT ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        let pattern = "%\(query)%"
        sqlite3_bind_text(stmt, 1, (pattern as NSString).utf8String, -1, nil)
        sqlite3_bind_int(stmt, 2, Int32(limit))
        var results: [(Int64, String, String, Date)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let id = sqlite3_column_int64(stmt, 0)
            let type = String(cString: sqlite3_column_text(stmt, 1))
            let content = String(cString: sqlite3_column_text(stmt, 2))
            let createdAt = Date(timeIntervalSince1970: Double(sqlite3_column_int64(stmt, 3)))
            results.append((id, type, content, createdAt))
        }
        sqlite3_finalize(stmt)
        return results
    }

    /// Delete entries older than specified days, including associated image files
    func deleteOlderThan(days: Int) -> Int {
        lock.lock()
        defer { lock.unlock() }
        let cutoff = Date().timeIntervalSince1970 - Double(days * 86400)

        // First, get all image entries to delete (to clean up files)
        let querySql = "SELECT content FROM clipboard WHERE type = 'image' AND created_at < ?;"
        var queryStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, querySql, -1, &queryStmt, nil) == SQLITE_OK {
            sqlite3_bind_int64(queryStmt, 1, Int64(cutoff))
            while sqlite3_step(queryStmt) == SQLITE_ROW {
                if let content = sqlite3_column_text(queryStmt, 0) {
                    let path = String(cString: content)
                    // Delete the image file
                    try? FileManager.default.removeItem(atPath: path)
                }
            }
            sqlite3_finalize(queryStmt)
        }

        // Then delete all entries from database
        let sql = "DELETE FROM clipboard WHERE created_at < ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
        sqlite3_bind_int64(stmt, 1, Int64(cutoff))
        sqlite3_step(stmt)
        let changes = Int(sqlite3_changes(db))
        sqlite3_finalize(stmt)
        return changes
    }

    /// Get total count of entries
    func totalCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let sql = "SELECT COUNT(*) FROM clipboard;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
        var count = 0
        if sqlite3_step(stmt) == SQLITE_ROW {
            count = Int(sqlite3_column_int(stmt, 0))
        }
        sqlite3_finalize(stmt)
        return count
    }
}
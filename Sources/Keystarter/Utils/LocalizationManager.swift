// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import Foundation

extension Notification.Name {
    static let languageChanged = Notification.Name("languageChanged")
}

/// Manages localization for the app.
final class LocalizationManager {

    static let shared = LocalizationManager()

    enum Language: String, CaseIterable {
        case system = "system"
        case english = "en"
        case simplifiedChinese = "zh-Hans"
        case traditionalChinese = "zh-Hant"

        var displayName: String {
            switch self {
            case .system: return L("settings.language.system")
            case .english: return "English"
            case .simplifiedChinese: return "简体中文"
            case .traditionalChinese: return "繁體中文"
            }
        }
    }

    private var strings: [String: String] = [:]

    private init() {
        loadLanguage()
    }

    var currentLanguage: Language {
        get {
            let code =
                UserDefaults.standard.string(forKey: "app.language") ?? Language.system.rawValue
            return Language(rawValue: code) ?? .system
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "app.language")
            loadLanguage()
        }
    }

    /// The effective language (resolves "system" to actual system language)
    private var effectiveLanguage: Language {
        let lang = currentLanguage
        if lang == .system {
            // Detect system language
            let preferredLanguage = Locale.preferredLanguages.first ?? "en"
            if preferredLanguage.hasPrefix("zh-Hans") {
                return .simplifiedChinese
            } else if preferredLanguage.hasPrefix("zh-Hant") || preferredLanguage.hasPrefix("zh-TW")
                || preferredLanguage.hasPrefix("zh-HK")
            {
                return .traditionalChinese
            } else {
                return .english
            }
        }
        return lang
    }

    private func loadLanguage() {
        strings = localizedStrings[effectiveLanguage] ?? [:]
        // Post notification for menu updates
        NotificationCenter.default.post(name: .languageChanged, object: nil)
    }

    func localized(_ key: String) -> String {
        return strings[key] ?? key
    }

    // MARK: - Localized Strings

    private let localizedStrings: [Language: [String: String]] = [
        .english: [
            // Settings Window
            "settings.title": "Keystarter Settings",
            "settings.tab.general": "General",
            "settings.tab.monitor": "Monitor",
            "settings.tab.clipboard": "Clipboard",
            "settings.tab.readlater": "Read Later",
            "settings.tab.notes": "Notes",
            "settings.tab.index": "Index",
            "settings.tab.contentIndex": "Content Index",
            "settings.tab.advanced": "Advanced",
            "settings.tab.about": "About",

            // General Tab
            "settings.theme": "Theme:",
            "settings.theme.system": "System",
            "settings.theme.light": "Light",
            "settings.theme.dark": "Dark",
            "settings.language": "Language:",
            "settings.language.system": "System",
            "settings.launcherHotkey": "Launcher Hotkey:",
            "settings.windowSwitcher.enable": "Bring windows to front on Cmd+Tab",
            "settings.hotkey.hint": "Click to record",
            "settings.statusbar": "Status Bar:",
            "settings.statusbar.system": "System",
            "settings.statusbar.light": "Light",
            "settings.statusbar.dark": "Dark",
            "settings.statusbar.hidden": "Hidden",
            "settings.cornerRadius": "Corner Radius:",
            "settings.opacity": "Opacity:",
            "settings.darkModeIcon.title": "Dark Mode Icon Adjustment",
            "settings.darkModeIcon.enable": "Enable dark mode icon adjustment",
            "settings.darkModeIcon.info":
                "Automatically dims and desaturates icons in dark mode for visual comfort. First adjustment may briefly lag due to image processing.",
            "settings.darkModeIcon.brightness": "Brightness:",
            "settings.darkModeIcon.saturation": "Saturation:",
            "settings.groupBy": "Group By:",
            "settings.groupBy.frequency": "Most Used",
            "settings.groupBy.category": "Category",
            "settings.groupBy.letter": "Letter",
            "settings.startAtLogin": "Start at Login:",
            "settings.startAtLogin.checkbox": "Automatically start at login",
            "settings.dockIcon": "Dock Icon:",
            "settings.dockIcon.checkbox": "Show Dock icon",
            "settings.monitor.modules": "Status Bar Modules",
            "settings.monitor.enable": "Enable Monitor",
            "settings.monitor.log.enable": "Enable Monitor Log",
            "settings.memory.color.white": "White",
            "settings.memory.color.orange": "Orange",
            "settings.memory.color.red": "Red",
            "settings.memory.color.blue": "Blue",
            "settings.memory.color.green": "Green",
            "settings.memory.color.purple": "Purple",
            "settings.memory.color.pink": "Pink",
            "settings.memory.color.teal": "Teal",
            "settings.memory.color.yellow": "Yellow",
            "settings.cpu.enabled": "CPU Usage",
            "settings.memory.enabled": "Memory Usage",
            "settings.log": "Log:",
            "settings.log.path": "Log Path:",
            "settings.log.enable": "Enable",
            "settings.log.choose": "Choose...",
            "settings.permissions": "Check Permissions...",

            // Index Settings
            "settings.index.file": "File Name Index",
            "settings.index.directories": "Directories to index:",
            "settings.index.ignored": "Directories to ignore:",
            "settings.index.maxDepth": "Max Depth:",
            "settings.index.selectDirectory": "Select a directory to add to index",
            "settings.index.content": "File Content Index",
            "settings.index.content.enable": "Index file contents for search",
            "settings.index.extensions": "File extensions to index content:",
            "settings.index.rebuild": "Rebuild Index",
            "settings.index.status": "%d files indexed",
            "settings.index.add": "Add",
            "settings.index.remove": "Remove",
            "settings.index.cancel": "Cancel",
            "settings.index.ignored.addTitle": "Add Ignored Directory",
            "settings.index.ignored.addMessage": "Enter directory name to ignore:",
            "settings.index.ext.addTitle": "Add File Extension",
            "settings.index.ext.addMessage": "Enter file extension (e.g., md, txt):",

            // Update Settings
            "settings.update": "Update:",
            "settings.update.frequency": "Check for updates:",
            "settings.update.frequency.everyLaunch": "Every launch",
            "settings.update.frequency.daily": "Daily",
            "settings.update.frequency.weekly": "Weekly",
            "settings.update.frequency.monthly": "Monthly",
            "settings.update.frequency.never": "Never",
            "settings.update.checkNow": "Check Now",

            // Clipboard Tab
            "settings.clipboard.enable": "Enable Clipboard History",
            "settings.clipboard.hotkey": "Hotkey:",
            "settings.clipboard.log.enable": "Enable Clipboard Log",
            "settings.clipboard.maxCount": "Max Count:",
            "settings.clipboard.maxCount.hint": "entries (groups: %@)",
            "settings.clipboard.maxDays": "Max Days:",
            "settings.clipboard.maxDays.hint": "days",
            "settings.clipboard.clear": "Clear Clipboard History",

            // About Tab
            "settings.about.version": "Version %@",
            "settings.about.copyright": "© 2026 Jia Liu. All rights reserved.",
            "settings.about.license": "License",
            "settings.about.notice": "Notice",

            // Advanced Tab
            "settings.power.title": "Power Management",
            "settings.power.preventDisplaySleep": "Prevent display sleep",
            "settings.power.preventSystemSleep": "Prevent system sleep",
            "settings.advanced.hiddenApps": "Hidden Apps:",
            "settings.advanced.hiddenApps.empty": "No hidden apps",
            "settings.advanced.hiddenApps.add": "Add...",
            "settings.advanced.hiddenApps.remove": "Remove",
            "settings.advanced.hiddenApps.addTitle": "Select App to Hide",
            // Launcher Log
            "settings.launcher.log.enable": "Enable Launcher Log",

            // Launcher Window
            "launcher.search.placeholder": "Search apps, files...",
            "launcher.grid.recent": "Recent",
            "launcher.grid.allApps": "All Apps",

            // Clipboard Panel
            "clipboard.empty": "No clipboard history",
            "clipboard.clear": "Clear History",
            "clipboard.settings": "Settings...",
            "clipboard.group.title": "Clipboard History",

            // Read Later
            "readlater.empty": "No saved URLs",
            "readlater.empty.hint": "Press Cmd+Option+S to save current browser tab",
            "readlater.saved": "Saved",
            "readlater.pluginDescription": "View and open saved URLs",
            "readlater.hotkey": "Hotkey:",
            "readlater.autoDelete": "Remove after opening",
            "readlater.log.enable": "Enable Read Later log",
            "readlater.error.title": "Failed to save URL",
            "readlater.error.permission":
                "Please allow automation access in System Settings > Privacy & Security > Automation",
            "readlater.error.noBrowser": "No supported browser is active",

            // Notes
            "notes.enabled": "Enable Notes",
            "notes.hotkey": "Hotkey:",
            "notes.font": "Font:",
            "notes.font.select": "Select...",
            "notes.font.hint": "Click to change note font",
            "notes.color": "Color:",
            "notes.lightColor": "Light Mode Color:",
            "notes.darkColor": "Dark Mode Color:",
            "notes.color.hint": "Click to change note background color",
            "notes.reset": "Reset",
            "settings.notes.log.enable": "Enable Notes Log",

            // Automation Permission Dialog
            "automation.permission.title": "Permission Required",
            "automation.permission.howto":
                "Keystarter needs permission to control %@ to get the current URL.",
            "automation.permission.grant": "Grant",
            "automation.permission.adjust": "Adjust Permissions",
            "automation.permission.retryHint":
                "Please try again after granting permission in the dialog.",

            // Menu Items
            "menu.about": "About Keystarter",
            "menu.settings": "Settings...",
            "menu.open": "Open Keystarter",
            "menu.checkUpdates": "Check for Updates...",
            "menu.monitor": "Monitor",
            "menu.clipboard": "Clipboard",
            "menu.windowSwitcher": "Window Switcher",
            "menu.startAtLogin": "Start at Login",
            "menu.notes": "Notes",
            "menu.notes.new": "New Note",
            "menu.notes.empty": "No notes",
            "menu.notes.disable": "Disable Notes",
            "menu.notes.enable": "Enable Notes",
            "menu.checkPermissions": "Check Permissions...",
            "menu.checkHotkeys": "Check Hotkeys...",
            "menu.closeWindow": "Close Window",
            "menu.quit": "Quit Keystarter",

            // Setup Wizard
            "setup.step.hotkeyLauncher": "Step 1 of 4: Launcher Hotkey",
            "setup.step.hotkeyLauncher.desc":
                "Set a global hotkey to open Keystarter from anywhere.\n\nDefault: ⌘ Space",
            "setup.step.accessibility": "Step 2 of 4: Accessibility",
            "setup.step.accessibility.desc":
                "Keystarter needs Accessibility permission for global hotkeys.\n\nClick Next to open System Settings.",
            "setup.step.automation": "Step 3 of 4: Automation",
            "setup.step.automation.desc":
                "Keystarter needs Automation permission to save browser URLs.\n\nClick Next to open System Settings and enable Safari (and other browsers).",
            "setup.step.done": "Step 4 of 4: Done",
            "setup.step.done.desc": "Setup complete!\n\nYou can now use Keystarter.",

            // Hotkey Conflict
            "hotkeys.conflict.title": "Hotkey Conflicts Detected",
            "hotkeys.conflict.message": "The following hotkeys may conflict with system shortcuts:",
            "hotkeys.conflict.none": "No hotkey conflicts detected.",
            "hotkeys.conflict.openSettings": "Open Keyboard Settings...",

            // Alerts
            "alert.clearHistory.title": "Clear Clipboard History?",
            "alert.clearHistory.message": "This will delete all clipboard entries.",
            "alert.clear": "Clear",
            "alert.cancel": "Cancel",
            "alert.permissions.title": "Accessibility Permission Required",
            "alert.permissions.message":
                "Keystarter needs Accessibility permission to paste content.",
            "alert.grant": "Grant Permission",
            "alert.indexLimit.title": "Index File Limit Exceeded",
            "alert.indexLimit.message":
                "Found %d files, exceeding the limit of %d. Please narrow your scan scope.",
            "alert.ok": "OK",

            // Permissions Status
            "permissions.status.title": "Permission Status",
            "permissions.status.allGranted": "All required permissions have been granted:",
            "permissions.status.clickToGrant": "Click buttons to grant permissions:",
            "permissions.status.ok": "OK",
            "permissions.status.close": "Close",
            "permissions.status.grant": "Grant",
            "permissions.status.accessibility": "Accessibility",
            "permissions.status.inputMonitoring": "Input Monitoring",
            "permissions.status.automation": "Automation",
            "permissions.status.automationHint": "Automation: Requested when using Read Later",
            "permissions.status.openAutomationSettings": "Open Automation Settings...",
            "permissions.status.resetAutomation": "Reset All Automation",

            // System Commands
            "command.sleep": "Sleep",
            "command.lock": "Lock Screen",
            "command.empty.trash": "Empty Trash",
            "command.restart": "Restart",
            "command.shutdown": "Shut Down",
            "command.logout": "Log Out",
            "command.pressEnter": "Press Enter to %@",

            // Status Modules
            "status.cpu.displayName": "CPU Usage",
            "status.memory.displayName": "Memory Usage",
            "settings.memory.barColor": "Bar Color:",
            "status.network.displayName": "Network",
            "status.disk.displayName": "Disk",
            "status.gpu.displayName": "GPU",
            "status.sensor.displayName": "Temperature",
            "status.gpu.note": "GPU info may vary by hardware",
            "status.sensor.note": "More sensors coming soon",
            "status.process.kill": "Kill Process",
            "status.process.forceKill": "Force Kill",
            "status.process.killFailed": "Failed to kill process",
            "status.process.name": "Process",
            "status.process.cpu": "CPU",
            "status.process.memory": "Memory",

            // Sensor Names
            "sensor.cpu.pcore": "CPU P-core",
            "sensor.cpu.ecore": "CPU E-core",
            "sensor.cpu.core": "CPU Core",
            "sensor.gpu": "GPU",
            "sensor.memory": "Memory",
            "sensor.battery": "Battery",
            "sensor.storage": "Storage",
            "sensor.airport": "Airport (WiFi)",
            "sensor.display": "Display",
            "sensor.thunderbolt": "Thunderbolt",
            "sensor.thunderbolt.left": "Thunderbolt Left",
            "sensor.thunderbolt.right": "Thunderbolt Right",
            "sensor.mainboard": "Mainboard",
            "sensor.airflow.left": "Airflow Left",
            "sensor.airflow.right": "Airflow Right",

            // Stock Plugin
            "stock.enterNameOrCode": "Enter stock name or code",
            "stock.example": "Example: AAPL or TSLA",
            "stock.noMatch": "No matching stock found",
            "stock.checkInput": "Please check your input",
            "stock.queryFailed": "Query failed",
            "stock.invalidURL": "Invalid URL",
            "stock.noData": "No data available",
            "stock.parseFailed": "Failed to parse data",
            "stock.unknown": "Unknown",
            "stock.detail.code": "Code",
            "stock.detail.name": "Name",
            "stock.detail.initials": "Initials",
            "stock.detail.price": "Current Price",
            "stock.detail.open": "Open",
            "stock.detail.high": "High",
            "stock.detail.low": "Low",
            "stock.detail.volume": "Volume",
            "stock.detail.shares": " shares",
            "stock.detail.amount": "Amount",
            "stock.detail.turnover": "Turnover Rate",
            "stock.detail.marketCap": "Market Cap",
            "stock.detail.circCap": "Circulating Cap",
            "stock.detail.peRatio": "P/E Ratio",
            "stock.detail.industry": "Industry",
            "stock.unit.trillion": "T",
            "stock.unit.hundredMillion": "B",
            "stock.unit.tenThousand": "K",
        ],

        .simplifiedChinese: [
            // Settings Window
            "settings.title": "Keystarter 设置",
            "settings.tab.general": "通用",
            "settings.tab.monitor": "监控",
            "settings.tab.clipboard": "剪切板",
            "settings.tab.index": "索引",
            "settings.tab.contentIndex": "内容索引",
            "settings.tab.advanced": "高级",
            "settings.tab.readlater": "稍后再看",
            "settings.tab.notes": "便签",
            "settings.tab.about": "关于",

            // General Tab
            "settings.theme": "主题：",
            "settings.theme.system": "跟随系统",
            "settings.theme.light": "浅色",
            "settings.theme.dark": "深色",
            "settings.language": "语言：",
            "settings.language.system": "跟随系统",
            "settings.launcherHotkey": "启动器快捷键：",
            "settings.windowSwitcher.enable": "Cmd+Tab 切换应用时自动将窗口前置",
            "settings.hotkey.hint": "点击录制",
            "settings.statusbar": "状态栏：",
            "settings.statusbar.system": "跟随系统",
            "settings.statusbar.light": "浅色",
            "settings.statusbar.dark": "深色",
            "settings.statusbar.hidden": "隐藏",
            "settings.cornerRadius": "圆角：",
            "settings.opacity": "透明度：",
            "settings.darkModeIcon.title": "深色模式图标调整",
            "settings.darkModeIcon.enable": "启用深色模式图标调整",
            "settings.darkModeIcon.info": "在深色模式下自动降低图标亮度和饱和度，提升视觉舒适度。首次调整可能略有延迟，因需处理图像。",
            "settings.darkModeIcon.brightness": "亮度：",
            "settings.darkModeIcon.saturation": "饱和度：",
            "settings.groupBy": "分组方式：",
            "settings.groupBy.frequency": "最常使用",
            "settings.groupBy.category": "按类别",
            "settings.groupBy.letter": "按字母",
            "settings.startAtLogin": "开机启动：",
            "settings.startAtLogin.checkbox": "开机时自动启动",
            "settings.dockIcon": "Dock 图标：",
            "settings.dockIcon.checkbox": "显示 Dock 图标",
            "settings.monitor.modules": "状态栏模块",
            "settings.monitor.enable": "启用监控",
            "settings.monitor.log.enable": "启用监控日志",
            "settings.memory.color.white": "白色",
            "settings.memory.color.orange": "橙色",
            "settings.memory.color.red": "红色",
            "settings.memory.color.blue": "蓝色",
            "settings.memory.color.green": "绿色",
            "settings.memory.color.purple": "紫色",
            "settings.memory.color.pink": "粉色",
            "settings.memory.color.teal": "青色",
            "settings.memory.color.yellow": "黄色",
            "settings.cpu.enabled": "CPU 使用率",
            "settings.memory.enabled": "内存使用",
            "settings.log": "日志：",
            "settings.log.path": "日志路径：",
            "settings.log.enable": "启用",
            "settings.log.choose": "选择...",
            "settings.permissions": "检查权限...",

            // Index Settings
            "settings.index.file": "文件名索引",
            "settings.index.directories": "索引目录：",
            "settings.index.ignored": "忽略目录：",
            "settings.index.maxDepth": "最大深度：",
            "settings.index.selectDirectory": "选择要添加到索引的目录",
            "settings.index.content": "文件内容索引",
            "settings.index.content.enable": "索引文件内容以便搜索",
            "settings.index.extensions": "索引内容的文件扩展名：",
            "settings.index.rebuild": "重建索引",
            "settings.index.status": "已索引 %d 个文件",
            "settings.index.add": "添加",
            "settings.index.remove": "移除",
            "settings.index.cancel": "取消",
            "settings.index.ignored.addTitle": "添加忽略目录",
            "settings.index.ignored.addMessage": "输入要忽略的目录名称：",
            "settings.index.ext.addTitle": "添加文件扩展名",
            "settings.index.ext.addMessage": "输入文件扩展名（如：md, txt）：",

            // Update Settings
            "settings.update": "更新：",
            "settings.update.frequency": "检查更新：",
            "settings.update.frequency.everyLaunch": "每次启动",
            "settings.update.frequency.daily": "每天",
            "settings.update.frequency.weekly": "每周",
            "settings.update.frequency.monthly": "每月",
            "settings.update.frequency.never": "从不",
            "settings.update.checkNow": "立即检查",

            // Clipboard Tab
            "settings.clipboard.enable": "启用剪贴板历史",
            "settings.clipboard.hotkey": "快捷键：",
            "settings.clipboard.log.enable": "启用剪贴板日志",
            "settings.clipboard.maxCount": "最大条数：",
            "settings.clipboard.maxCount.hint": "条 (分组: %@)",
            "settings.clipboard.maxDays": "保留天数：",
            "settings.clipboard.maxDays.hint": "天",
            "settings.clipboard.clear": "清空剪切板历史",

            // About Tab
            "settings.about.version": "版本 %@",
            "settings.about.copyright": "© 2026 Jia Liu. 保留所有权利。",
            "settings.about.license": "许可证",
            "settings.about.notice": "声明",

            // Advanced Tab
            "settings.power.title": "电源管理",
            "settings.power.preventDisplaySleep": "保持屏幕常亮",
            "settings.power.preventSystemSleep": "保持系统唤醒",
            "settings.advanced.hiddenApps": "隐藏的应用：",
            "settings.advanced.hiddenApps.empty": "没有隐藏的应用",
            "settings.advanced.hiddenApps.add": "添加...",
            "settings.advanced.hiddenApps.remove": "移除",
            "settings.advanced.hiddenApps.addTitle": "选择要隐藏的应用",

            // Launcher Log
            "settings.launcher.log.enable": "启用启动器日志",

            // Launcher Window
            "launcher.search.placeholder": "搜索应用、文件...",
            "launcher.grid.recent": "最近使用",
            "launcher.grid.allApps": "所有应用",

            // Clipboard Panel
            "clipboard.empty": "无剪切板历史",
            "clipboard.clear": "清空历史",
            "clipboard.settings": "设置...",
            "clipboard.group.title": "剪切板历史",

            // Read Later
            "readlater.empty": "没有收藏的网址",
            "readlater.empty.hint": "按 Cmd+Option+S 收藏当前浏览器标签页",
            "readlater.saved": "已收藏",
            "readlater.pluginDescription": "查看并打开收藏的网址",
            "readlater.hotkey": "快捷键：",
            "readlater.autoDelete": "打开后删除",
            "readlater.log.enable": "启用稍后再看日志",
            "readlater.error.title": "收藏失败",
            "readlater.error.permission": "请在系统设置 > 隐私与安全性 > 自动化中授权",
            "readlater.error.noBrowser": "当前没有支持的浏览器",

            // Notes
            "notes.enabled": "启用便签",
            "notes.hotkey": "快捷键：",
            "notes.font": "字体：",
            "notes.font.select": "选择...",
            "notes.font.hint": "点击更改便签字体",
            "notes.color": "颜色：",
            "notes.lightColor": "浅色模式颜色：",
            "notes.darkColor": "深色模式颜色：",
            "notes.color.hint": "点击更改便签背景颜色",
            "notes.reset": "重置",
            "settings.notes.log.enable": "启用便签日志",

            // Automation Permission Dialog
            "automation.permission.title": "需要权限",
            "automation.permission.howto": "Keystarter 需要授权控制 %@ 才能获取当前网址。",
            "automation.permission.grant": "授权",
            "automation.permission.adjust": "调整权限",
            "automation.permission.retryHint": "请在授权对话框中允许后重试。",

            // Menu Items
            "menu.about": "关于 Keystarter",
            "menu.settings": "设置...",
            "menu.open": "打开 Keystarter",
            "menu.checkUpdates": "检查更新...",
            "menu.monitor": "监控",
            "menu.clipboard": "剪贴板",
            "menu.windowSwitcher": "窗口切换",
            "menu.startAtLogin": "登录时启动",
            "menu.notes": "便签",
            "menu.notes.new": "新建便签",
            "menu.notes.empty": "暂无便签",
            "menu.notes.disable": "禁用便签",
            "menu.notes.enable": "启用便签",
            "menu.checkPermissions": "检查权限...",
            "menu.checkHotkeys": "检查快捷键...",
            "menu.closeWindow": "关闭窗口",
            "menu.quit": "退出 Keystarter",

            // Setup Wizard
            "setup.step.hotkeyLauncher": "第 1/4 步：启动器快捷键",
            "setup.step.hotkeyLauncher.desc": "设置全局快捷键以从任何位置打开 Keystarter。\n\n默认：⌘ Space",
            "setup.step.accessibility": "第 2/4 步：辅助功能",
            "setup.step.accessibility.desc": "Keystarter 需要辅助功能权限才能使用全局快捷键。\n\n点击下一步打开系统设置。",
            "setup.step.automation": "第 3/4 步：自动化",
            "setup.step.automation.desc":
                "Keystarter 需要自动化权限来保存浏览器 URL。\n\n点击下一步打开系统设置并启用 Safari（及其他浏览器）。",
            "setup.step.done": "第 4/4 步：完成",
            "setup.step.done.desc": "设置完成！\n\n您现在可以使用 Keystarter 了。",

            // Hotkey Conflict
            "hotkeys.conflict.title": "检测到快捷键冲突",
            "hotkeys.conflict.message": "以下快捷键可能与系统快捷键冲突：",
            "hotkeys.conflict.none": "未检测到快捷键冲突。",
            "hotkeys.conflict.openSettings": "打开键盘设置...",

            // Alerts
            "alert.clearHistory.title": "清空剪切板历史？",
            "alert.clearHistory.message": "这将删除所有剪切板条目。",
            "alert.clear": "清空",
            "alert.cancel": "取消",
            "alert.permissions.title": "需要辅助功能权限",
            "alert.permissions.message": "Keystarter 需要辅助功能权限来粘贴内容。",
            "alert.grant": "授予权限",
            "alert.indexLimit.title": "索引文件数量超限",
            "alert.indexLimit.message": "发现 %d 个文件，超过上限 %d。请缩小扫描范围。",
            "alert.ok": "确定",

            // Permissions Status
            "permissions.status.title": "权限状态",
            "permissions.status.allGranted": "所有必需权限已授予：",
            "permissions.status.clickToGrant": "点击按钮授权所需权限：",
            "permissions.status.ok": "确定",
            "permissions.status.close": "关闭",
            "permissions.status.grant": "授权",
            "permissions.status.accessibility": "辅助功能",
            "permissions.status.inputMonitoring": "输入监控",
            "permissions.status.automation": "自动化",
            "permissions.status.automationHint": "自动化：使用稍后阅读时自动请求",
            "permissions.status.openAutomationSettings": "打开自动化设置...",
            "permissions.status.resetAutomation": "重置所有自动化权限",

            // System Commands
            "command.sleep": "睡眠",
            "command.lock": "锁定屏幕",
            "command.empty.trash": "清空废纸篓",
            "command.restart": "重新启动",
            "command.shutdown": "关机",
            "command.logout": "注销",
            "command.pressEnter": "按回车执行%@",

            // Status Modules
            "status.cpu.displayName": "CPU 使用率",
            "status.memory.displayName": "内存使用",
            "settings.memory.barColor": "柱状图颜色：",
            "status.network.displayName": "网络",
            "status.disk.displayName": "硬盘",
            "status.gpu.displayName": "GPU",
            "status.sensor.displayName": "温度",
            "status.gpu.note": "GPU 信息因硬件而异",
            "status.sensor.note": "更多传感器即将推出",
            "status.process.kill": "终止进程",
            "status.process.forceKill": "强制终止",
            "status.process.killFailed": "终止进程失败",
            "status.process.name": "进程",
            "status.process.cpu": "CPU",
            "status.process.memory": "内存",

            // Sensor Names
            "sensor.cpu.pcore": "CPU 性能核",
            "sensor.cpu.ecore": "CPU 能效核",
            "sensor.cpu.core": "CPU 核心",
            "sensor.gpu": "GPU",
            "sensor.memory": "内存",
            "sensor.battery": "电池",
            "sensor.storage": "硬盘",
            "sensor.airport": "无线网卡",
            "sensor.display": "显示器",
            "sensor.thunderbolt": "雷雳接口",
            "sensor.thunderbolt.left": "左侧雷雳",
            "sensor.thunderbolt.right": "右侧雷雳",
            "sensor.mainboard": "主板",
            "sensor.airflow.left": "左侧气流",
            "sensor.airflow.right": "右侧气流",

            // Stock Plugin
            "stock.enterNameOrCode": "请输入股票名称或代码",
            "stock.example": "例如：AAPL 或 TSLA",
            "stock.noMatch": "未找到匹配的股票",
            "stock.checkInput": "请检查输入是否正确",
            "stock.queryFailed": "查询失败",
            "stock.invalidURL": "无效的URL",
            "stock.noData": "无数据",
            "stock.parseFailed": "解析数据失败",
            "stock.unknown": "未知",
            "stock.detail.code": "股票代码",
            "stock.detail.name": "股票名称",
            "stock.detail.initials": "首字母",
            "stock.detail.price": "当前价格",
            "stock.detail.open": "今日开盘",
            "stock.detail.high": "今日最高",
            "stock.detail.low": "今日最低",
            "stock.detail.volume": "成交量",
            "stock.detail.shares": "股",
            "stock.detail.amount": "成交额",
            "stock.detail.turnover": "换手率",
            "stock.detail.marketCap": "总市值",
            "stock.detail.circCap": "流通市值",
            "stock.detail.peRatio": "市盈率",
            "stock.detail.industry": "所属行业",
            "stock.unit.trillion": "万亿",
            "stock.unit.hundredMillion": "亿",
            "stock.unit.tenThousand": "万",
        ],

        .traditionalChinese: [
            // Settings Window
            "settings.title": "Keystarter 設定",
            "settings.tab.general": "一般",
            "settings.tab.monitor": "監控",
            "settings.tab.clipboard": "剪貼簿",
            "settings.tab.index": "索引",
            "settings.tab.contentIndex": "內容索引",
            "settings.tab.advanced": "進階",
            "settings.tab.readlater": "稍後再讀",
            "settings.tab.notes": "便籤",
            "settings.tab.about": "關於",

            // General Tab
            "settings.theme": "主題：",
            "settings.theme.system": "跟隨系統",
            "settings.theme.light": "淺色",
            "settings.theme.dark": "深色",
            "settings.language": "語言：",
            "settings.language.system": "跟隨系統",
            "settings.launcherHotkey": "啟動器快速鍵：",
            "settings.windowSwitcher.enable": "Cmd+Tab 切換應用程式時自動將視窗前置",
            "settings.hotkey.hint": "點擊錄製",
            "settings.statusbar": "狀態列：",
            "settings.statusbar.system": "跟隨系統",
            "settings.statusbar.light": "淺色",
            "settings.statusbar.dark": "深色",
            "settings.statusbar.hidden": "隱藏",
            "settings.cornerRadius": "圓角：",
            "settings.opacity": "透明度：",
            "settings.darkModeIcon.title": "深色模式圖示調整",
            "settings.darkModeIcon.enable": "啟用深色模式圖示調整",
            "settings.darkModeIcon.info": "在深色模式下自動降低圖示亮度和飽和度，提升視覺舒適度。首次調整可能略有延遲，因需處理圖像。",
            "settings.darkModeIcon.brightness": "亮度：",
            "settings.darkModeIcon.saturation": "飽和度：",
            "settings.groupBy": "分組方式：",
            "settings.groupBy.frequency": "最常使用",
            "settings.groupBy.category": "按類別",
            "settings.groupBy.letter": "按字母",
            "settings.startAtLogin": "開機啟動：",
            "settings.startAtLogin.checkbox": "開機時自動啟動",
            "settings.dockIcon": "Dock 圖示：",
            "settings.dockIcon.checkbox": "顯示 Dock 圖示",
            "settings.monitor.modules": "狀態列模組",
            "settings.monitor.log.enable": "啟用監控日誌",
            "settings.memory.color.white": "白色",
            "settings.memory.color.orange": "橙色",
            "settings.memory.color.red": "紅色",
            "settings.memory.color.blue": "藍色",
            "settings.memory.color.green": "綠色",
            "settings.memory.color.purple": "紫色",
            "settings.memory.color.pink": "粉色",
            "settings.memory.color.teal": "青色",
            "settings.memory.color.yellow": "黃色",
            "settings.cpu.enabled": "CPU 使用率",
            "settings.memory.enabled": "記憶體使用",
            "settings.contentIndex": "檔案內容索引：",
            "settings.contentIndex.checkbox": "索引檔案內容以便搜尋",
            "settings.log": "日誌：",
            "settings.log.path": "日誌路徑：",
            "settings.log.enable": "啟用",
            "settings.log.choose": "選擇...",
            "settings.permissions": "檢查權限...",

            // Update Settings
            "settings.update": "更新：",
            "settings.update.frequency": "檢查更新：",
            "settings.update.frequency.everyLaunch": "每次啟動",
            "settings.update.frequency.daily": "每天",
            "settings.update.frequency.weekly": "每週",
            "settings.update.frequency.monthly": "每月",
            "settings.update.frequency.never": "從不",
            "settings.update.checkNow": "立即檢查",

            // Clipboard Tab
            "settings.clipboard.enable": "啟用剪貼簿歷史",
            "settings.clipboard.hotkey": "快速鍵：",
            "settings.clipboard.log.enable": "啟用剪貼簿日誌",
            "settings.clipboard.maxCount": "最大條數：",
            "settings.clipboard.maxCount.hint": "條 (分組: %@)",
            "settings.clipboard.maxDays": "保留天數：",
            "settings.clipboard.maxDays.hint": "天",
            "settings.clipboard.clear": "清空剪貼簿歷史",

            // About Tab
            "settings.about.version": "版本 %@",
            "settings.about.copyright": "© 2026 Jia Liu. 保留所有權利。",
            "settings.about.license": "授權條款",
            "settings.about.notice": "聲明",

            // Advanced Tab
            "settings.power.title": "電源管理",
            "settings.power.preventDisplaySleep": "保持螢幕常亮",
            "settings.power.preventSystemSleep": "保持系統喚醒",
            "settings.advanced.hiddenApps": "隱藏的應用：",
            "settings.advanced.hiddenApps.empty": "沒有隱藏的應用",
            "settings.advanced.hiddenApps.add": "新增...",
            "settings.advanced.hiddenApps.remove": "移除",
            "settings.advanced.hiddenApps.addTitle": "選擇要隱藏的應用",

            // Launcher Log
            "settings.launcher.log.enable": "啟用啟動器日誌",

            // Launcher Window
            "launcher.search.placeholder": "搜尋應用、檔案...",
            "launcher.grid.recent": "最近使用",
            "launcher.grid.allApps": "所有應用",

            // Clipboard Panel
            "clipboard.empty": "無剪貼簿歷史",
            "clipboard.clear": "清空歷史",
            "clipboard.settings": "設定...",
            "clipboard.group.title": "剪貼簿歷史",

            // Read Later
            "readlater.empty": "沒有收藏的網址",
            "readlater.empty.hint": "按 Cmd+Option+S 收藏目前瀏覽器分頁",
            "readlater.saved": "已收藏",
            "readlater.pluginDescription": "查看並開啟收藏的網址",
            "readlater.hotkey": "快速鍵：",
            "readlater.autoDelete": "開啟後刪除",
            "readlater.log.enable": "啟用稍後再讀日誌",
            "readlater.error.title": "收藏失敗",
            "readlater.error.permission": "請在系統設定 > 隱私權與安全性 > 自動操作中授權",
            "readlater.error.noBrowser": "目前沒有支援的瀏覽器",

            // Notes
            "notes.enabled": "啟用便籤",
            "notes.hotkey": "快速鍵：",
            "notes.font": "字體：",
            "notes.font.select": "選擇...",
            "notes.font.hint": "點擊更改便籤字體",
            "notes.color": "顏色：",
            "notes.lightColor": "淺色模式顏色：",
            "notes.darkColor": "深色模式顏色：",
            "notes.color.hint": "點擊更改便籤背景顏色",
            "notes.reset": "重置",
            "settings.notes.log.enable": "啟用便籤日誌",

            // Automation Permission Dialog
            "automation.permission.title": "需要權限",
            "automation.permission.howto": "Keystarter 需要授權控制 %@ 才能取得目前網址。",
            "automation.permission.grant": "授權",
            "automation.permission.adjust": "調整權限",
            "automation.permission.retryHint": "請在授權對話框中允許後重試。",

            // Menu Items
            "menu.about": "關於 Keystarter",
            "menu.settings": "設定...",
            "menu.open": "開啟 Keystarter",
            "menu.checkUpdates": "檢查更新...",
            "menu.monitor": "監控",
            "menu.clipboard": "剪貼簿",
            "menu.windowSwitcher": "視窗切換",
            "menu.startAtLogin": "登入時啟動",
            "menu.notes": "便籤",
            "menu.notes.new": "新增便籤",
            "menu.notes.empty": "暫無便籤",
            "menu.notes.disable": "停用便籤",
            "menu.notes.enable": "啟用便籤",
            "menu.checkPermissions": "檢查權限...",
            "menu.checkHotkeys": "檢查快速鍵...",
            "menu.closeWindow": "關閉視窗",
            "menu.quit": "結束 Keystarter",

            // Setup Wizard
            "setup.step.hotkeyLauncher": "第 1/4 步：啟動器快速鍵",
            "setup.step.hotkeyLauncher.desc": "設定全域快速鍵以從任何位置開啟 Keystarter。\n\n預設：⌘ Space",
            "setup.step.accessibility": "第 2/4 步：輔助功能",
            "setup.step.accessibility.desc": "Keystarter 需要輔助功能權限才能使用全域快速鍵。\n\n點擊下一步開啟系統設定。",
            "setup.step.automation": "第 3/4 步：自動化",
            "setup.step.automation.desc":
                "Keystarter 需要自動化權限來儲存瀏覽器 URL。\n\n點擊下一步開啟系統設定並啟用 Safari（及其他瀏覽器）。",
            "setup.step.done": "第 4/4 步：完成",
            "setup.step.done.desc": "設定完成！\n\n您現在可以使用 Keystarter 了。",

            // Hotkey Conflict
            "hotkeys.conflict.title": "檢測到快速鍵衝突",
            "hotkeys.conflict.message": "以下快速鍵可能與系統快速鍵衝突：",
            "hotkeys.conflict.none": "未檢測到快速鍵衝突。",
            "hotkeys.conflict.openSettings": "開啟鍵盤設定...",

            // Alerts
            "alert.clearHistory.title": "清空剪貼簿歷史？",
            "alert.clearHistory.message": "這將刪除所有剪貼簿條目。",
            "alert.clear": "清空",
            "alert.cancel": "取消",
            "alert.permissions.title": "需要輔助功能權限",
            "alert.permissions.message": "Keystarter 需要輔助功能權限來貼上內容。",
            "alert.grant": "授予權限",
            "alert.indexLimit.title": "索引檔案數量超限",
            "alert.indexLimit.message": "發現 %d 個檔案，超過上限 %d。請縮小掃描範圍。",
            "alert.ok": "確定",

            // Permissions Status
            "permissions.status.title": "權限狀態",
            "permissions.status.allGranted": "所有必需權限已授予：",
            "permissions.status.clickToGrant": "點擊按鈕授權所需權限：",
            "permissions.status.ok": "確定",
            "permissions.status.close": "關閉",
            "permissions.status.grant": "授權",
            "permissions.status.accessibility": "輔助功能",
            "permissions.status.inputMonitoring": "輸入監控",
            "permissions.status.automation": "自動化",
            "permissions.status.automationHint": "自動化：使用稍後閱讀時自動請求",
            "permissions.status.openAutomationSettings": "打開自動化設定...",
            "permissions.status.resetAutomation": "重置所有自動化權限",

            // System Commands
            "command.sleep": "睡眠",
            "command.lock": "鎖定螢幕",
            "command.empty.trash": "清空垃圾桶",
            "command.restart": "重新啟動",
            "command.shutdown": "關機",
            "command.logout": "登出",
            "command.pressEnter": "按 Enter 執行%@",

            // Status Modules
            "status.cpu.displayName": "CPU 使用率",
            "status.memory.displayName": "記憶體使用",
            "settings.memory.barColor": "柱狀圖顏色：",
            "status.network.displayName": "網路",
            "status.disk.displayName": "硬碟",
            "status.gpu.displayName": "GPU",
            "status.sensor.displayName": "溫度",
            "status.gpu.note": "GPU 資訊因硬體而異",
            "status.sensor.note": "更多感應器即將推出",
            "status.process.kill": "終止程序",
            "status.process.forceKill": "強制終止",
            "status.process.killFailed": "終止程序失敗",
            "status.process.name": "程序",
            "status.process.cpu": "CPU",
            "status.process.memory": "記憶體",

            // Sensor Names
            "sensor.cpu.pcore": "CPU 效能核心",
            "sensor.cpu.ecore": "CPU 節能核心",
            "sensor.cpu.core": "CPU 核心",
            "sensor.gpu": "GPU",
            "sensor.memory": "記憶體",
            "sensor.battery": "電池",
            "sensor.storage": "硬碟",
            "sensor.airport": "無線網卡",
            "sensor.display": "顯示器",
            "sensor.thunderbolt": "雷靂接口",
            "sensor.thunderbolt.left": "左側雷靂",
            "sensor.thunderbolt.right": "右側雷靂",
            "sensor.mainboard": "主機板",
            "sensor.airflow.left": "左側氣流",
            "sensor.airflow.right": "右側氣流",

            // Stock Plugin
            "stock.enterNameOrCode": "請輸入股票名稱或代碼",
            "stock.example": "例如：AAPL 或 TSLA",
            "stock.noMatch": "未找到匹配的股票",
            "stock.checkInput": "請檢查輸入是否正確",
            "stock.queryFailed": "查詢失敗",
            "stock.invalidURL": "無效的URL",
            "stock.noData": "無數據",
            "stock.parseFailed": "解析數據失敗",
            "stock.unknown": "未知",
            "stock.detail.code": "股票代碼",
            "stock.detail.name": "股票名稱",
            "stock.detail.initials": "首字母",
            "stock.detail.price": "當前價格",
            "stock.detail.open": "今日開盤",
            "stock.detail.high": "今日最高",
            "stock.detail.low": "今日最低",
            "stock.detail.volume": "成交量",
            "stock.detail.shares": "股",
            "stock.detail.amount": "成交額",
            "stock.detail.turnover": "換手率",
            "stock.detail.marketCap": "總市值",
            "stock.detail.circCap": "流通市值",
            "stock.detail.peRatio": "市盈率",
            "stock.detail.industry": "所屬行業",
            "stock.unit.trillion": "萬億",
            "stock.unit.hundredMillion": "億",
            "stock.unit.tenThousand": "萬",
        ],
    ]
}

// MARK: - Convenience Function

func L(_ key: String) -> String {
    return LocalizationManager.shared.localized(key)
}

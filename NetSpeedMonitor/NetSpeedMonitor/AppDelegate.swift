import Cocoa

struct AppTrafficInfo {
    let name: String
    let speed: Double
    let totalBytes: UInt64
    let icon: NSImage?
    let pid: Int32?
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var menu: NSMenu!
    var timer: Timer?
    var hiddenWindow: NSWindow?
    var panelWindow: NSPanel?
    var glassView: SpeedDisplayView?
    var scrollView: NSScrollView?
    var savedScrollPosition: CGFloat = 0
    
    var uploadSpeed: Double = 0.0
    var downloadSpeed: Double = 0.0
    var lastRecv: UInt64 = 0
    var lastSent: UInt64 = 0
    
    var lastAppBytes: [String: UInt64] = [:]
    var lastAppUpdateTime: Date?
    var currentApps: [AppTrafficInfo] = []
    var topTrafficApps: [AppTrafficInfo] = []
    var appTotalBytes: [String: UInt64] = [:]
    var appIcons: NSCache<NSString, NSImage> = NSCache()
    let dataLock = NSLock()
    
    var showUpload: Bool = false
    var showDownload: Bool = true
    
    var settingsPath: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".netspeed_settings.json")
    }
    
    var trafficDataPath: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".netspeed_traffic.json")
    }
    
    var plistPath: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/com.netspeed.app.plist")
    }
    
    override init() {
        super.init()
        appIcons.countLimit = 50
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        ProcessInfo.processInfo.disableAutomaticTermination("网速监控运行中")
        NSApp.setActivationPolicy(.accessory)
        UserDefaults.standard.register(defaults: ["NSApplicationCrashOnExceptions": true])
        
        createHiddenWindow()
        loadSettings()
        
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.title = "网速显示"
        
        createMenu()
        
        let counters = getNetworkCounters()
        lastRecv = counters.recv
        lastSent = counters.sent
        
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateAllData()
        }
        
        if let timer = timer {
            RunLoop.current.add(timer, forMode: .common)
        }
    }
    
    func createHiddenWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [],
            backing: .buffered,
            defer: false
        )
        window.level = .floating
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        window.orderOut(nil)
        hiddenWindow = window
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        hiddenWindow?.close()
        saveTrafficData()
        ProcessInfo.processInfo.enableAutomaticTermination("网速监控已停止")
    }
    
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        return .terminateNow
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }
    
    func createMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        
        appMenu.addItem(NSMenuItem(title: "关于 网速显示", action: #selector(showAbout), keyEquivalent: ""))
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(NSMenuItem(title: "关闭窗口", action: #selector(closePanel), keyEquivalent: "w"))
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(NSMenuItem(title: "退出 网速显示", action: #selector(quitApp), keyEquivalent: "q"))
        
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        NSApp.mainMenu = mainMenu
        
        let statusButton = statusItem.button
        statusButton?.action = #selector(statusBarButtonClicked(_:))
        statusButton?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }
    
    @objc func showAbout() {
        NSApp.orderFrontStandardAboutPanel(nil)
    }
    
    @objc func closePanel() {
        if let scrollView = scrollView {
            savedScrollPosition = scrollView.contentView.bounds.origin.y
        }
        panelWindow?.close()
    }
    
    @objc func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        if let panel = panelWindow, panel.isVisible {
            if let scrollView = scrollView {
                savedScrollPosition = scrollView.contentView.bounds.origin.y
            }
            panel.close()
            return
        }
        showGlassPanel()
    }
    
    func showGlassPanel() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Constants.contentWidth, height: Constants.contentHeight),
            styleMask: [.nonactivatingPanel, .borderless, .hudWindow],
            backing: .buffered,
            defer: false
        )
        
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isFloatingPanel = true
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        
        let visualEffectView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: Constants.contentWidth, height: Constants.contentHeight))
        visualEffectView.wantsLayer = true
        visualEffectView.blendingMode = .behindWindow
        if #available(macOS 10.14, *) {
            visualEffectView.material = .hudWindow
        } else {
            visualEffectView.material = .light
        }
        visualEffectView.state = .active
        visualEffectView.layer?.cornerRadius = Constants.cornerRadius
        visualEffectView.layer?.masksToBounds = true
        visualEffectView.layer?.shadowColor = NSColor.black.withAlphaComponent(0.25).cgColor
        visualEffectView.layer?.shadowOffset = NSSize(width: 0, height: -5)
        visualEffectView.layer?.shadowRadius = 15
        visualEffectView.layer?.shadowOpacity = 1.0
        visualEffectView.layer?.shadowPath = CGPath(roundedRect: NSRect(x: 0, y: 0, width: Constants.contentWidth, height: Constants.contentHeight), cornerWidth: Constants.cornerRadius, cornerHeight: Constants.cornerRadius, transform: nil)
        
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: Constants.contentWidth, height: Constants.contentHeight))
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.horizontalScrollElasticity = .none
        scrollView.verticalScrollElasticity = .allowed
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        
        let clipView = scrollView.contentView
        clipView.drawsBackground = false
        
        let glassView = SpeedDisplayView(frame: NSRect(x: 0, y: 0, width: Constants.contentWidth, height: 600))
        glassView.autoresizingMask = [.width]
        glassView.showUpload = showUpload
        glassView.showDownload = showDownload
        glassView.isStartupEnabled = isStartupEnabled()
        
        glassView.onQuit = { [weak self] in
            self?.panelWindow?.close()
            self?.quitApp()
        }
        
        glassView.onToggleUpload = { [weak self] in
            self?.toggleUpload()
        }
        
        glassView.onToggleDownload = { [weak self] in
            self?.toggleDownload()
        }
        
        glassView.onToggleStartup = { [weak self] in
            self?.toggleStartup()
        }
        
        glassView.onResetTraffic = { [weak self] in
            self?.resetTraffic()
        }
        
        scrollView.documentView = glassView
        self.scrollView = scrollView
        
        if savedScrollPosition > 0 {
            DispatchQueue.main.async {
                scrollView.contentView.scroll(to: NSPoint(x: 0, y: self.savedScrollPosition))
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }
        
        visualEffectView.addSubview(scrollView)
        panel.contentView = visualEffectView
        
        self.glassView = glassView
        
        if let button = statusItem.button {
            let buttonFrame = button.window?.frame ?? NSRect(x: 0, y: 0, width: 100, height: 25)
            let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            
            var panelX = buttonFrame.origin.x + buttonFrame.width / 2 - Constants.contentWidth / 2
            var panelY = buttonFrame.origin.y - Constants.contentHeight - 8
            
            if panelX < 10 { panelX = 10 }
            if panelX + Constants.contentWidth > screenFrame.width - 10 {
                panelX = screenFrame.width - Constants.contentWidth - 10
            }
            if panelY < 10 { panelY = 10 }
            
            panel.setFrameOrigin(NSPoint(x: panelX, y: panelY))
        }
        
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.panelWindow = panel
        
        updateGlassView()
    }
    
    func updateGlassView() {
        guard let glassView = glassView else { return }
        
        dataLock.lock()
        let apps = currentApps
        let topApps = topTrafficApps
        dataLock.unlock()
        
        glassView.showUpload = showUpload
        glassView.showDownload = showDownload
        glassView.isStartupEnabled = isStartupEnabled()
        glassView.updateSpeed(download: downloadSpeed, upload: uploadSpeed, apps: apps, topTrafficApps: topApps)
    }
    
    func resetTraffic() {
        dataLock.lock()
        appTotalBytes.removeAll()
        dataLock.unlock()
        
        saveTrafficData()
        updateGlassView()
    }
    
    func updateAllData() {
        let counters = getNetworkCounters()
        
        if counters.recv >= lastRecv {
            downloadSpeed = Double(counters.recv - lastRecv)
        } else {
            downloadSpeed = Double(counters.recv)
        }
        
        if counters.sent >= lastSent {
            uploadSpeed = Double(counters.sent - lastSent)
        } else {
            uploadSpeed = Double(counters.sent)
        }
        
        lastRecv = counters.recv
        lastSent = counters.sent
        
        updateAppTrafficSync()
        updateUI()
    }
    
    func updateAppTrafficSync() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
        task.arguments = ["-P", "-n", "-l", "1", "-x"]
        
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            
            if let output = String(data: data, encoding: .utf8) {
                calculateAppSpeeds(output)
            }
        } catch { }
    }
    
    func getNetworkCounters() -> (recv: UInt64, sent: UInt64) {
        var interfaceAddresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaceAddresses) == 0 else { return (0, 0) }
        
        var totalRecv: UInt64 = 0
        var totalSent: UInt64 = 0
        
        var ptr = interfaceAddresses
        while ptr != nil {
            let addr = ptr!.pointee
            if addr.ifa_addr.pointee.sa_family == UInt8(AF_LINK) {
                if let data = addr.ifa_data {
                    let networkData = data.assumingMemoryBound(to: if_data.self).pointee
                    totalRecv += UInt64(networkData.ifi_ibytes)
                    totalSent += UInt64(networkData.ifi_obytes)
                }
            }
            ptr = addr.ifa_next
        }
        
        freeifaddrs(interfaceAddresses)
        return (totalRecv, totalSent)
    }
    
    func calculateAppSpeeds(_ output: String) {
        var currentBytes: [String: (bytes: UInt64, pid: Int32?)] = [:]
        let now = Date()
        
        for line in output.components(separatedBy: "\n") {
            if line.hasPrefix("time") || line.isEmpty { continue }
            
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            if parts.count >= 5 {
                let processInfo = String(parts[1])
                let (processName, pid) = ProcessNameHelper.extractProcessNameAndPid(processInfo)
                
                if ProcessNameHelper.isSystemProcess(processName) { continue }
                
                let appName = ProcessNameHelper.normalizeAppName(processName)
                
                if let bytesIn = UInt64(parts[4]) {
                    if let existing = currentBytes[appName] {
                        currentBytes[appName] = (bytes: existing.bytes + bytesIn, pid: existing.pid ?? pid)
                    } else {
                        currentBytes[appName] = (bytes: bytesIn, pid: pid)
                    }
                }
            }
        }
        
        var apps: [AppTrafficInfo] = []
        
        dataLock.lock()
        
        let timeDiff: Double
        if let lastTime = lastAppUpdateTime {
            timeDiff = now.timeIntervalSince(lastTime)
        } else {
            timeDiff = 0
        }
        
        if timeDiff > 0 {
            for (name, info) in currentBytes {
                let lastBytes = lastAppBytes[name]
                var bytesDiff: UInt64 = 0
                var speed: Double = 0
                
                if let prevBytes = lastBytes {
                    if info.bytes >= prevBytes {
                        bytesDiff = info.bytes - prevBytes
                    } else {
                        bytesDiff = info.bytes
                    }
                    speed = Double(bytesDiff) / timeDiff
                }
                
                if bytesDiff > 0 {
                    appTotalBytes[name, default: 0] += bytesDiff
                }
                
                let icon = getAppIcon(forPid: info.pid, name: name)
                let totalBytes = appTotalBytes[name] ?? 0
                let displayName = getLocalizedAppName(forPid: info.pid, processName: name)
                
                apps.append(AppTrafficInfo(
                    name: displayName,
                    speed: speed,
                    totalBytes: totalBytes,
                    icon: icon,
                    pid: info.pid
                ))
            }
        }
        
        lastAppBytes = currentBytes.mapValues { $0.bytes }
        lastAppUpdateTime = now
        
        var keysToRemove: [String] = []
        for key in lastAppBytes.keys {
            if currentBytes[key] == nil {
                keysToRemove.append(key)
            }
        }
        for key in keysToRemove {
            lastAppBytes.removeValue(forKey: key)
        }
        
        dataLock.unlock()
        
        apps.sort { $0.speed > $1.speed }
        
        var topApps: [AppTrafficInfo] = []
        let sortedByTotal = appTotalBytes.sorted { $0.value > $1.value }
        for (name, totalBytes) in sortedByTotal.prefix(3) {
            let icon = getAppIcon(forPid: nil, name: name)
            let displayName = getLocalizedAppName(forPid: nil, processName: name)
            topApps.append(AppTrafficInfo(
                name: displayName,
                speed: 0,
                totalBytes: totalBytes,
                icon: icon,
                pid: nil
            ))
        }
        
        dataLock.lock()
        self.currentApps = Array(apps.prefix(3))
        self.topTrafficApps = topApps
        dataLock.unlock()
    }
    
    func getAppIcon(forPid pid: Int32?, name: String) -> NSImage? {
        let cacheKey = "\(name)_\(pid ?? 0)" as NSString
        if let cachedIcon = appIcons.object(forKey: cacheKey) {
            return cachedIcon
        }
        
        var icon: NSImage? = nil
        
        if let pid = pid, pid > 0 {
            if let app = NSRunningApplication(processIdentifier: pid) {
                icon = app.icon
            }
        }
        
        if icon == nil {
            let runningApps = NSWorkspace.shared.runningApplications
            let nameLower = name.lowercased()
            
            for app in runningApps {
                guard !app.isHidden else { continue }
                
                if let localizedName = app.localizedName {
                    let localizedNameLower = localizedName.lowercased()
                    
                    if localizedNameLower == nameLower {
                        icon = app.icon
                        break
                    }
                    
                    if localizedNameLower.contains(nameLower) || nameLower.contains(localizedNameLower) {
                        icon = app.icon
                    }
                }
                
                if icon == nil, let bundleId = app.bundleIdentifier {
                    let bundleIdLower = bundleId.lowercased()
                    
                    if bundleIdLower.contains(nameLower) {
                        icon = app.icon
                    }
                    
                    let bundleName = bundleId.components(separatedBy: ".").last ?? ""
                    if bundleName.lowercased() == nameLower {
                        icon = app.icon
                        break
                    }
                }
                
                if icon != nil { break }
            }
        }
        
        if icon == nil {
            if let mapping = AppMapping.find(for: name) {
                for app in NSWorkspace.shared.runningApplications {
                    if let bundleId = app.bundleIdentifier,
                       bundleId.lowercased().contains(mapping.normalizedName.lowercased()) {
                        icon = app.icon
                        break
                    }
                }
            }
        }
        
        if icon == nil {
            if #available(macOS 11.0, *) {
                icon = NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil)
            } else {
                icon = NSImage(named: NSImage.applicationIconName)
            }
        }
        
        if let icon = icon {
            appIcons.setObject(icon, forKey: cacheKey)
        }
        
        return icon
    }
    
    func getLocalizedAppName(forPid pid: Int32?, processName: String) -> String {
        if let pid = pid, pid > 0 {
            if let app = NSRunningApplication(processIdentifier: pid) {
                if let localizedName = app.localizedName, !localizedName.isEmpty {
                    return localizedName
                }
            }
        }
        
        let runningApps = NSWorkspace.shared.runningApplications
        let processNameLower = processName.lowercased()
        
        for app in runningApps {
            guard !app.isHidden else { continue }
            
            if let localizedName = app.localizedName {
                let localizedNameLower = localizedName.lowercased()
                
                if localizedNameLower == processNameLower {
                    return localizedName
                }
                
                if localizedNameLower.contains(processNameLower) || processNameLower.contains(localizedNameLower) {
                    return localizedName
                }
            }
            
            if let bundleId = app.bundleIdentifier {
                let bundleIdLower = bundleId.lowercased()
                
                if bundleIdLower.contains(processNameLower) {
                    return app.localizedName ?? processName
                }
                
                let bundleName = bundleId.components(separatedBy: ".").last ?? ""
                if bundleName.lowercased() == processNameLower {
                    return app.localizedName ?? processName
                }
            }
        }
        
        if let mapping = AppMapping.find(for: processName) {
            return mapping.displayName
        }
        
        return ProcessNameHelper.cleanProcessName(processName)
    }
    
    func updateUI() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.updateUI()
            }
            return
        }
        
        var titleParts: [String] = []
        if showDownload {
            titleParts.append("↓\(SpeedFormatter.formatSpeedShort(downloadSpeed))")
        }
        if showUpload {
            titleParts.append("↑\(SpeedFormatter.formatSpeedShort(uploadSpeed))")
        }
        statusItem.title = titleParts.isEmpty ? "网速显示" : titleParts.joined(separator: " ")
        
        if panelWindow?.isVisible == true {
            updateGlassView()
        }
    }
    
    @objc func toggleUpload() {
        showUpload.toggle()
        saveSettings()
        updateUI()
    }
    
    @objc func toggleDownload() {
        showDownload.toggle()
        saveSettings()
        updateUI()
    }
    
    @objc func toggleStartup() {
        if isStartupEnabled() {
            disableStartup()
        } else {
            enableStartup()
        }
        updateUI()
    }
    
    @objc func quitApp() {
        timer?.invalidate()
        NSApp.terminate(nil)
    }
    
    func isStartupEnabled() -> Bool {
        return FileManager.default.fileExists(atPath: plistPath.path)
    }
    
    func enableStartup() {
        let appPath = Bundle.main.bundlePath
        let plistContent = """
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.netspeed.app</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/open</string>
        <string>\(appPath)</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
</dict>
</plist>
"""
        
        do {
            try plistContent.write(to: plistPath, atomically: true, encoding: .utf8)
        } catch {
            print("Failed to create startup plist: \(error)")
        }
    }
    
    func disableStartup() {
        do {
            try FileManager.default.removeItem(at: plistPath)
        } catch {
            print("Failed to remove startup plist: \(error)")
        }
    }
    
    func saveSettings() {
        let settings: [String: Any] = [
            "showUpload": showUpload,
            "showDownload": showDownload
        ]
        
        do {
            let data = try JSONSerialization.data(withJSONObject: settings, options: .prettyPrinted)
            try data.write(to: settingsPath)
        } catch {
            print("Failed to save settings: \(error)")
        }
        
        saveTrafficData()
    }
    
    func saveTrafficData() {
        dataLock.lock()
        let totalBytes = appTotalBytes
        dataLock.unlock()
        
        let trafficData: [String: Any] = [
            "totalBytes": totalBytes.mapValues { String($0) },
            "lastUpdate": Date().timeIntervalSince1970
        ]
        
        do {
            let data = try JSONSerialization.data(withJSONObject: trafficData, options: .prettyPrinted)
            try data.write(to: trafficDataPath)
        } catch {
            print("Failed to save traffic data: \(error)")
        }
    }
    
    func loadSettings() {
        guard FileManager.default.fileExists(atPath: settingsPath.path) else { return }
        
        do {
            let data = try Data(contentsOf: settingsPath)
            if let settings = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                showUpload = settings["showUpload"] as? Bool ?? false
                showDownload = settings["showDownload"] as? Bool ?? true
            }
        } catch {
            print("Failed to load settings: \(error)")
        }
        
        loadTrafficData()
    }
    
    func loadTrafficData() {
        guard FileManager.default.fileExists(atPath: trafficDataPath.path) else { return }
        
        do {
            let data = try Data(contentsOf: trafficDataPath)
            if let trafficData = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let totalBytes = trafficData["totalBytes"] as? [String: String] {
                dataLock.lock()
                appTotalBytes = totalBytes.compactMapValues { UInt64($0) }
                dataLock.unlock()
            }
        } catch {
            print("Failed to load traffic data: \(error)")
        }
    }
}

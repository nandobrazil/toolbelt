import AppKit
import UserNotifications

final class SystemMonitorModule: NSObject, ToolbeltModule, NSMenuDelegate {
    let identifier = "systemMonitor"
    let title = String(localized: "Monitor do sistema")
    let summary = String(localized: "RAM, CPU e disco em gráficos, alertas quando apertar e ações para liberar memória.")
    let symbolName = "gauge.with.dots.needle.33percent"

    private static let backgroundSampleInterval = 60
    private static let liveSampleInterval = 2
    private static let notificationCategory = "toolbelt.system.pressure"

    private enum Alert: String {
        case disk
        case swap
        case pressure
    }

    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private var sampleTimer: Timer?
    private var alertThrottle = AlertThrottle()
    private var sampleInterval: Int?
    private var isRunning = false
    private var isLive = false
    private let sampler = SystemSampler()
    private let activityTracker = AppActivityTracker()
    private let usageSampler = AppUsageSampler()
    private let usageQueue = DispatchQueue(label: "dev.oconde.toolbelt.app-usage", qos: .userInitiated)
    private(set) var history = MetricsHistory()
    weak var liveModel: MonitorModel? {
        didSet { liveModel?.requestSample = { [weak self] in self?.sample() } }
    }
    private(set) var snapshot = SystemSnapshot()
    private var registeredSettings: SystemMonitorSettings?
    var onOpenReport: (() -> Void)?
    var onOpenMonitor: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onChange: (() -> Void)?

    private var settings: SystemMonitorSettings { AppSettings.shared.values.systemMonitor }
    private var isShownInMenuBar: Bool {
        settings.showInMenuBar || AppSettings.shared.values.menuBar.inlineInfo.contains { [.memory, .swap, .disk].contains($0) }
    }

    func start() {
        isRunning = true
        activityTracker.start()
        registerNotificationActions()
        applySettings()
    }

    func setLive(_ live: Bool) {
        guard live != isLive else { return }
        isLive = live
        scheduleSampling()
        if live {
            usageQueue.async { [usageSampler] in usageSampler.reset() }
            sample()
        }
    }

    func stop() {
        isRunning = false
        activityTracker.stop()
        scheduleSampling()
        removeStatusItem()
        registeredSettings = nil
        alertThrottle = AlertThrottle()
    }

    func settingsDidChange() {
        applySettings()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        sample()
        rebuildMenu()
    }

    private func applySettings() {
        let current = settings
        scheduleSampling()
        guard current != registeredSettings else { return }
        let didEnableAlerts = current.alertsEnabled && registeredSettings?.alertsEnabled == false
        registeredSettings = current
        if current.showInMenuBar {
            createStatusItemIfNeeded()
        } else {
            removeStatusItem()
        }
        if didEnableAlerts {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        sample()
    }

    private func scheduleSampling() {
        let interval = Self.sampleInterval(
            refreshSeconds: settings.refreshSeconds,
            isShown: isRunning && isShownInMenuBar,
            hasAlerts: isRunning && settings.alertsEnabled,
            isLive: isLive
        )
        guard interval != sampleInterval else { return }
        sampleInterval = interval
        sampleTimer?.invalidate()
        sampleTimer = nil
        guard let interval else { return }
        sampleTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(interval), repeats: true) { [weak self] _ in
            self?.sample()
        }
        sampleTimer?.tolerance = isLive ? 0 : TimeInterval(interval) / 2
    }

    static func sampleInterval(refreshSeconds: Int, isShown: Bool, hasAlerts: Bool, isLive: Bool = false) -> Int? {
        if isLive {
            return liveSampleInterval
        }
        if isShown {
            return max(refreshSeconds, 5)
        }
        return hasAlerts ? max(refreshSeconds, backgroundSampleInterval) : nil
    }

    private func createStatusItemIfNeeded() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "toolbelt.system"
        item.button?.imagePosition = .imageLeading
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    private func removeStatusItem() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
    }

    func sample() {
        snapshot = sampler.snapshot()
        history.append(MetricsPoint(
            date: Date(),
            memoryRatio: snapshot.memoryUsedRatio,
            cpuRatio: snapshot.cpuRatio,
            swapUsed: snapshot.swapUsed,
            pressureLevel: snapshot.pressureLevel
        ))
        if isRunning {
            updateTitle()
            evaluateAlerts()
            onChange?()
        }
        if isLive {
            publishLiveMetrics()
        }
    }

    func heaviestApps(limit: Int) -> [AppUsage] {
        Array(usageQueue.sync { usageSampler.sample() }.filter(\.canQuit).prefix(limit))
    }

    private func publishLiveMetrics() {
        guard let liveModel else { return }
        liveModel.snapshot = snapshot
        liveModel.points = history.points
        liveModel.now = Date()
        usageQueue.async { [weak self, usageSampler] in
            let usages = usageSampler.sample()
            let audible = AudibleApplications.current()
            DispatchQueue.main.async {
                self?.publish(usages, audible: audible)
            }
        }
    }

    private func publish(_ usages: [AppUsage], audible: Set<pid_t>) {
        guard isLive, let liveModel else { return }
        let now = Date()
        liveModel.usages = usages
        liveModel.idleApps = MemoryRelief.idleApps(
            among: usages,
            frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier,
            audible: audible
        ) { activityTracker.idleTime(of: $0, now: now) }
    }

    private func registerNotificationActions() {
        let category = UNNotificationCategory(
            identifier: Self.notificationCategory,
            actions: [UNNotificationAction(identifier: Self.notificationCategory, title: String(localized: "Liberar memória…"), options: [.foreground])],
            intentIdentifiers: [],
            options: []
        )
        NotificationRouter.shared.register(category) { [weak self] action in
            guard action != UNNotificationDismissActionIdentifier else { return }
            self?.onOpenMonitor?()
        }
    }

    private var warningLevel: Int {
        let current = settings
        if snapshot.pressureLevel >= 4 || snapshot.diskFreeRatio < 0.05 {
            return 2
        }
        let swapLimit = UInt64(current.swapWarningGigabytes) * 1_073_741_824
        if snapshot.pressureLevel >= 2
            || snapshot.diskFreeRatio * 100 < Double(current.diskWarningPercent)
            || snapshot.swapUsed >= swapLimit {
            return 1
        }
        return 0
    }

    private func updateTitle() {
        guard let button = statusItem?.button else { return }
        let current = settings
        var parts: [String] = []
        if current.showsMemory {
            parts.append("\(Int((snapshot.memoryUsedRatio * 100).rounded()))%")
        }
        if current.showsSwap {
            parts.append("swap \(ByteFormat.memory(snapshot.swapUsed))")
        }
        if current.showsDisk {
            parts.append(ByteFormat.storage(snapshot.diskFree))
        }
        let color: NSColor
        switch warningLevel {
        case 2: color = .systemRed
        case 1: color = .systemOrange
        default: color = .labelColor
        }
        let symbol = NSImage(systemSymbolName: "memorychip", accessibilityDescription: String(localized: "Monitor do sistema"))?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .medium))
        if warningLevel > 0 {
            button.image = symbol?.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [color]))
        } else {
            symbol?.isTemplate = true
            button.image = symbol
        }
        let text = parts.isEmpty ? "" : " " + parts.joined(separator: " · ")
        button.attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .foregroundColor: color,
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            ]
        )
        button.toolTip = String(localized: "RAM \(ByteFormat.memory(snapshot.memoryUsed)) de \(ByteFormat.memory(snapshot.memoryTotal)) · disco livre \(ByteFormat.storage(snapshot.diskFree))")
    }

    private func rebuildMenu() {
        menu.removeAllItems()
        menu.addItem(sectionHeader(String(localized: "Memória")))
        menu.addItem(disabledMenuItem(String(localized: "Em uso \(ByteFormat.memory(snapshot.memoryUsed)) de \(ByteFormat.memory(snapshot.memoryTotal)) (\(Int((snapshot.memoryUsedRatio * 100).rounded()))%)")))
        menu.addItem(disabledMenuItem(String(localized: "     apps \(ByteFormat.memory(snapshot.memoryApp)) · fixa \(ByteFormat.memory(snapshot.memoryWired)) · comprimida \(ByteFormat.memory(snapshot.memoryCompressed))")))
        menu.addItem(disabledMenuItem(String(localized: "     cache \(ByteFormat.memory(snapshot.memoryCached)) (liberado quando faltar)")))
        menu.addItem(disabledMenuItem(String(localized: "Pressão \(snapshot.pressureTitle)")))
        menu.addItem(disabledMenuItem(String(localized: "Swap \(ByteFormat.memory(snapshot.swapUsed)) de \(ByteFormat.memory(snapshot.swapTotal))")))
        menu.addItem(.separator())
        menu.addItem(sectionHeader(String(localized: "Disco")))
        menu.addItem(disabledMenuItem(String(localized: "Livre \(ByteFormat.storage(snapshot.diskFree)) de \(ByteFormat.storage(snapshot.diskTotal)) (\(Int((snapshot.diskFreeRatio * 100).rounded()))%)")))
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: String(localized: "Monitor e liberar memória…")) { [weak self] in
            self?.onOpenMonitor?()
        })
        menu.addItem(ActionMenuItem(title: String(localized: "Relatório completo (macscan)…")) { [weak self] in
            self?.onOpenReport?()
        })
        menu.addItem(ActionMenuItem(title: String(localized: "Abrir o Monitor de Atividade")) {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
        })
        menu.addItem(ActionMenuItem(title: String(localized: "Configurar…")) { [weak self] in
            self?.onOpenSettings?()
        })
    }

    private func evaluateAlerts() {
        let current = settings
        guard current.alertsEnabled else {
            alertThrottle = AlertThrottle()
            return
        }
        let diskPercent = snapshot.diskFreeRatio * 100
        let swapLimit = UInt64(current.swapWarningGigabytes) * 1_073_741_824
        update(
            .disk,
            isActive: diskPercent < Double(current.diskWarningPercent),
            isCleared: diskPercent >= Double(current.diskWarningPercent) + 2,
            message: String(localized: "Disco quase cheio: \(ByteFormat.storage(snapshot.diskFree)) livres (\(Int(diskPercent.rounded()))%).")
        )
        update(
            .swap,
            isActive: snapshot.swapUsed >= swapLimit,
            isCleared: snapshot.swapUsed < swapLimit * 3 / 4,
            message: String(localized: "Swap alta: \(ByteFormat.memory(snapshot.swapUsed)) em uso. Fechar apps pesados ou reiniciar libera.")
        )
        update(
            .pressure,
            isActive: snapshot.pressureLevel >= 2,
            isCleared: snapshot.pressureLevel < 2,
            message: String(localized: "Memória sob pressão \(snapshot.pressureTitle).")
        )
    }

    private func update(_ alert: Alert, isActive: Bool, isCleared: Bool, message: String) {
        guard alertThrottle.shouldNotify(alert.rawValue, isActive: isActive, isCleared: isCleared, at: Date()) else { return }
        guard alert != .disk, let heaviest = heaviestApps(limit: 1).first else {
            NotificationRouter.shared.post(identifier: "toolbelt.system.\(alert.rawValue)", title: "Toolbelt", body: message)
            return
        }
        NotificationRouter.shared.post(
            identifier: "toolbelt.system.\(alert.rawValue)",
            title: "Toolbelt",
            body: message + " " + String(localized: "Quem mais usa: \(heaviest.name), \(ByteFormat.memory(heaviest.footprint))."),
            category: Self.notificationCategory
        )
    }
}

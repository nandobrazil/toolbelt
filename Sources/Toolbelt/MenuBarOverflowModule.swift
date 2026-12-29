import AppKit

final class MenuBarOverflowModule: ToolbeltModule {
    let identifier = "menuBarOverflow"
    let title = String(localized: "Esconder ícones da barra")
    let summary = String(localized: "Esconde ícones da barra e mostra todos num painel abaixo do cinto.")
    let symbolName = "menubar.arrow.up.rectangle"
    let requiresAccessibility = true

    private static let collapsedLength: CGFloat = 10_000
    private static let revealSettleDelay: TimeInterval = 0.6
    private static let popupPollInterval: TimeInterval = 0.3
    private static let popupDetectionWindow: TimeInterval = 3
    private static let popupMaximumWait: TimeInterval = 300

    private var separatorItem: NSStatusItem?
    private var autoCollapseTimer: Timer?
    private var popupWatchTimer: Timer?
    private static let moveRevealDelay: TimeInterval = 0.4
    private static let collapseSettleDelay: TimeInterval = 0.6
    private static let applicationLaunchDelay: TimeInterval = 2
    private static let slowScanThreshold: TimeInterval = 0.5

    private(set) var isCollapsed = false
    private(set) var cachedExtras: [MenuBarExtra] = []
    private var cachedSeparatorMinX: CGFloat?
    private var isMovingItem = false
    private var isRefreshingCache = false
    private var pendingRefreshCompletions: [([MenuBarExtra]) -> Void] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var screenObserver: NSObjectProtocol?
    private var scheduledRefresh: DispatchWorkItem?
    var onStateChange: (() -> Void)?
    var onLayoutChange: (() -> Void)?

    func start() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "toolbelt.separator"
        item.button?.attributedTitle = NSAttributedString(
            string: "┊",
            attributes: [.foregroundColor: NSColor.tertiaryLabelColor]
        )
        item.button?.toolTip = String(localized: "Arraste com ⌘ os ícones para a esquerda deste traço para escondê-los")
        separatorItem = item
        collapse()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleRefresh(after: Self.applicationLaunchDelay)
            })
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleRefresh(after: Self.applicationLaunchDelay)
        }
    }

    func accessibilityDidChange() {
        guard AccessibilityPermission.isTrusted else { return }
        refreshCache()
    }

    private func scheduleRefresh(after delay: TimeInterval) {
        scheduledRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refreshCache() }
        scheduledRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func refreshCache(completion: (([MenuBarExtra]) -> Void)? = nil) {
        if let completion {
            pendingRefreshCompletions.append(completion)
        }
        guard isCollapsed, !isRefreshingCache else { return }
        isRefreshingCache = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let startedAt = ProcessInfo.processInfo.systemUptime
            let extras = MenuBarExtras.all()
            let elapsed = ProcessInfo.processInfo.systemUptime - startedAt
            if elapsed > Self.slowScanThreshold {
                NSLog("Toolbelt: slow menu bar scan, found \(extras.count) items in \(String(format: "%.2f", elapsed)) s")
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRefreshingCache = false
                guard self.isCollapsed else { return }
                self.cachedExtras = extras
                self.cachedSeparatorMinX = self.separatorItem?.button?.window?.frame.minX
                let hidden = MenuBarExtras.hidden(from: extras)
                let completions = self.pendingRefreshCompletions
                self.pendingRefreshCompletions.removeAll()
                completions.forEach { $0(hidden) }
                self.onLayoutChange?()
            }
        }
    }

    func stop() {
        scheduledRefresh?.cancel()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers.removeAll()
        autoCollapseTimer?.invalidate()
        popupWatchTimer?.invalidate()
        if let separatorItem {
            NSStatusBar.system.removeStatusItem(separatorItem)
        }
        separatorItem = nil
        isCollapsed = false
        onStateChange?()
    }

    func hiddenExtras() -> [MenuBarExtra] {
        if !isCollapsed {
            collapse()
        }
        return MenuBarExtras.hidden(from: cachedExtras)
    }

    func layout() -> MenuBarLayout {
        guard let separatorX = cachedSeparatorMinX else { return MenuBarLayout() }
        let visibleStart = MenuBarExtras.visibleAreaStart()
        var layout = MenuBarLayout()
        for (extra, identifier) in zip(cachedExtras, MenuBarExtras.identifiers(for: cachedExtras)) {
            let isHidden = extra.frame.minX < separatorX
            let item = MenuBarLayoutItem(
                id: identifier,
                title: extra.title,
                label: extra.label,
                icon: extra.icon,
                systemIdentifier: extra.systemIdentifier,
                isMovable: extra.isMovable,
                isBehindNotch: !isHidden && extra.frame.minX < visibleStart
            )
            if isHidden {
                layout.hidden.append(item)
            } else {
                layout.visible.append(item)
            }
        }
        return layout
    }

    func moveItem(withID identifier: String, to target: MenuBarLayoutTarget, completion: @escaping (MenuBarMoveOutcome) -> Void) {
        guard AccessibilityPermission.isTrusted else {
            completion(.failed(String(localized: "Precisa da permissão de Acessibilidade para mover ícones.")))
            return
        }
        guard NSMenu.menuBarVisible() else {
            completion(.failed(String(localized: "A barra de menus está escondida agora (tela cheia ou ocultar automaticamente). Nada foi movido.")))
            return
        }
        guard NSApp.isActive, separatorItem != nil, !isMovingItem else {
            completion(.failed(String(localized: "Deixe a janela de Configurações na frente e arraste de novo.")))
            return
        }
        isMovingItem = true
        let wasCollapsed = isCollapsed
        reveal()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.moveRevealDelay) { [weak self] in
            DispatchQueue.global(qos: .userInitiated).async {
                let outcome = MenuBarItemMover.move(itemWithID: identifier, to: target) {
                    DispatchQueue.main.sync { self?.separatorItem?.button?.window?.frame }
                }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isMovingItem = false
                    if outcome.isFailure {
                        CrashReporter.shared.record("menubar.move_failed", attrs: ["reason": .string(outcome.message)])
                    }
                    guard wasCollapsed else {
                        completion(outcome)
                        return
                    }
                    self.collapse()
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.moveRevealDelay) {
                        self.refreshCache { _ in completion(outcome) }
                    }
                }
            }
        }
    }

    func toggleArrangeMode() {
        if isCollapsed {
            reveal()
            scheduleAutoCollapse(after: TimeInterval(AppSettings.shared.values.menuBar.arrangeModeSeconds))
        } else {
            collapse()
        }
    }

    func collapse() {
        guard let separatorItem else { return }
        autoCollapseTimer?.invalidate()
        popupWatchTimer?.invalidate()
        separatorItem.length = Self.collapsedLength
        separatorItem.button?.isHidden = true
        isCollapsed = true
        onStateChange?()
        scheduleRefresh(after: Self.collapseSettleDelay)
    }

    func open(_ extra: MenuBarExtra) {
        reveal()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.revealSettleDelay) { [weak self] in
            let existingWindows = MenuBarExtras.overlayWindows(of: extra.processIdentifier)
            extra.press()
            self?.collapseWhenPopupCloses(for: extra.processIdentifier, ignoring: existingWindows)
        }
    }

    private func reveal() {
        guard let separatorItem else { return }
        autoCollapseTimer?.invalidate()
        separatorItem.length = NSStatusItem.variableLength
        separatorItem.button?.isHidden = false
        isCollapsed = false
        onStateChange?()
    }

    private func collapseWhenPopupCloses(for processIdentifier: pid_t, ignoring existingWindows: Set<CGWindowID>) {
        popupWatchTimer?.invalidate()
        var sawPopup = false
        var elapsed: TimeInterval = 0
        popupWatchTimer = Timer.scheduledTimer(withTimeInterval: Self.popupPollInterval, repeats: true) { [weak self] timer in
            elapsed += Self.popupPollInterval
            let isOpen = !MenuBarExtras.overlayWindows(of: processIdentifier).isSubset(of: existingWindows)
            if isOpen {
                sawPopup = true
            }
            let popupClosed = sawPopup && !isOpen
            let popupNeverAppeared = !sawPopup && elapsed >= Self.popupDetectionWindow
            if popupClosed || popupNeverAppeared || elapsed >= Self.popupMaximumWait {
                timer.invalidate()
                self?.collapse()
            }
        }
    }

    private func scheduleAutoCollapse(after delay: TimeInterval) {
        autoCollapseTimer?.invalidate()
        autoCollapseTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            if NSEvent.modifierFlags.contains(.command) {
                self.scheduleAutoCollapse(after: delay)
            } else {
                self.collapse()
            }
        }
    }
}

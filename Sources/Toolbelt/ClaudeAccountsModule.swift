import AppKit

enum AccountBadge {
    static func image(for account: String, diameter: CGFloat = 16) -> NSImage {
        let color = NSColor(hex: AppSettings.shared.values.claude.colorHex(for: account))
        let size = NSSize(width: diameter, height: diameter)
        let image = NSImage(size: size, flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            let text = account.count > 2 ? String(account.prefix(2)) : account
            let font = NSFont.systemFont(ofSize: diameter * (text.count > 1 ? 0.5 : 0.62), weight: .bold)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
            let textSize = text.size(withAttributes: attributes)
            text.draw(
                at: NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2),
                withAttributes: attributes
            )
            return true
        }
        image.isTemplate = false
        return image
    }
}

final class ClaudeAccountsModule: NSObject, ToolbeltModule, NSMenuDelegate {
    let identifier = "claudeAccounts"
    let title = String(localized: "Contas do Claude")
    let summary = String(localized: "Alterna entre contas do Claude Code e mostra o uso de cada uma.")
    let symbolName = "sparkle"

    private static let maximumTitleLength = 12

    private let files = ClaudeAccountFiles()
    private let readingQueue = DispatchQueue(label: "dev.oconde.toolbelt.claude-accounts", qos: .userInitiated)
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private var report = ClaudeStatusReport()
    private var isRunning = false
    private var resetTimer: Timer?
    private var fileWatchers: [String: FileWatcher] = [:]
    private var hotKeyIdentifiers: [UInt32] = []
    private var registeredShortcuts: [String: KeyCombo] = [:]
    var onOpenSettings: (() -> Void)?
    var onChange: (() -> Void)?
    var onCommandFinished: ((CommandLineToolError?) -> Void)?

    var activeAccount: ClaudeAccountSummary? { report.activeAccount }

    var accounts: [ClaudeAccountSummary] { report.accounts }

    func start() {
        isRunning = true
        menu.delegate = self
        applyStatusItemVisibility()
        refresh(includingLatestSession: true)
        registerTerminalShortcuts()
    }

    private func applyStatusItemVisibility() {
        if AppSettings.shared.values.claude.showInMenuBar {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.autosaveName = "toolbelt.claude"
            item.button?.imagePosition = .imageLeading
            item.menu = menu
            statusItem = item
            updateTitle()
        } else if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    func openTerminal(for account: String) {
        Terminal.run("eval \"$(\(CommandLineTool.shellCommand("cca")) pin \(account))\" && cd ~ && clear && claude")
    }

    private func registerTerminalShortcuts() {
        hotKeyIdentifiers.forEach(HotKeyCenter.shared.unregister)
        hotKeyIdentifiers.removeAll()
        registeredShortcuts = AppSettings.shared.values.claude.terminalShortcuts
        for (account, combo) in registeredShortcuts {
            if let identifier = HotKeyCenter.shared.register(combo, handler: { [weak self] in
                self?.openTerminal(for: account)
            }) {
                hotKeyIdentifiers.append(identifier)
            }
        }
    }

    func stop() {
        isRunning = false
        resetTimer?.invalidate()
        fileWatchers.removeAll()
        hotKeyIdentifiers.forEach(HotKeyCenter.shared.unregister)
        hotKeyIdentifiers.removeAll()
        registeredShortcuts = [:]
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
    }

    func settingsDidChange() {
        applyStatusItemVisibility()
        updateTitle()
        onChange?()
        if registeredShortcuts != AppSettings.shared.values.claude.terminalShortcuts {
            registerTerminalShortcuts()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
        refresh(includingLatestSession: true)
    }

    func refresh(includingLatestSession: Bool = false) {
        readingQueue.async { [weak self, files] in
            let fresh = files.report(includingLatestSession: includingLatestSession)
            DispatchQueue.main.async {
                self?.apply(fresh, keepsLatestSession: !includingLatestSession)
            }
        }
    }

    private func apply(_ fresh: ClaudeStatusReport, keepsLatestSession: Bool) {
        guard isRunning else { return }
        var fresh = fresh
        if keepsLatestSession {
            fresh.latestSession = report.latestSession
        }
        let changed = fresh != report
        report = fresh
        watchAccountFiles()
        scheduleResetRefresh()
        guard changed else { return }
        updateTitle()
        rebuildMenu()
        onChange?()
    }

    private func watchAccountFiles() {
        let paths = files.watchedPaths(for: accounts)
        for path in fileWatchers.keys where !paths.contains(path) {
            fileWatchers[path] = nil
        }
        for path in paths where fileWatchers[path] == nil {
            fileWatchers[path] = FileWatcher(path: path) { [weak self] in self?.refresh() }
        }
    }

    private func scheduleResetRefresh() {
        resetTimer?.invalidate()
        let now = Date()
        let nextReset = accounts
            .flatMap { [$0.fiveHour.resetDate, $0.sevenDay.resetDate] }
            .compactMap { $0 }
            .filter { $0 > now }
            .min()
        guard let nextReset else { return }
        resetTimer = Timer.scheduledTimer(withTimeInterval: nextReset.timeIntervalSince(now) + 2, repeats: false) { [weak self] _ in
            self?.updateTitle()
            self?.onChange?()
            self?.rebuildMenu()
            self?.scheduleResetRefresh()
        }
    }

    func use(_ account: String) {
        files.activate(account)
        refresh()
    }

    func login(_ account: String) {
        Terminal.run("\(CommandLineTool.shellCommand("cca")) login \(account)")
    }

    func rename(_ account: String, alias: String) {
        change(["rename", account] + (alias.isEmpty ? [] : [alias]))
    }

    func addAccount(alias: String) {
        change(["add"] + (alias.isEmpty ? [] : [alias]))
    }

    func remove(_ account: String) {
        change(["remove", account])
    }

    private func change(_ arguments: [String]) {
        CommandLineTool.run("cca", arguments: arguments) { [weak self] result in
            self?.refresh()
            switch result {
            case .success: self?.onCommandFinished?(nil)
            case .failure(let error): self?.onCommandFinished?(error)
            }
        }
    }

    private func updateTitle() {
        guard let button = statusItem?.button else { return }
        guard let active = report.activeAccount else {
            let image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Claude")
            image?.isTemplate = true
            button.image = image
            button.title = ""
            return
        }
        button.image = AccountBadge.image(for: active.account)
        let settings = AppSettings.shared.values.claude
        var parts: [String] = []
        if settings.showNameInTitle {
            parts.append(Self.shortened(active.shortName))
        }
        if settings.showUsageInTitle, let percent = active.fiveHour.currentPercent {
            parts.append("\(percent)%")
        }
        button.title = parts.isEmpty ? "" : " " + parts.joined(separator: " · ")
        button.toolTip = String(localized: "Conta ativa: \(active.shortName) · \(active.emailOrPlaceholder)")
    }

    private static func shortened(_ text: String) -> String {
        text.count > maximumTitleLength ? String(text.prefix(maximumTitleLength - 1)) + "…" : text
    }

    private func rebuildMenu() {
        menu.removeAllItems()
        guard !report.accounts.isEmpty else {
            menu.addItem(disabledMenuItem(String(localized: "Lendo as contas do Claude Code…")))
            return
        }

        if let active = report.activeAccount {
            let header = disabledMenuItem(String(localized: "Ativa agora: \(active.shortName)"))
            header.image = AccountBadge.image(for: active.account)
            menu.addItem(header)
            menu.addItem(.separator())
        }
        menu.addItem(sectionHeader(String(localized: "Trocar para")))
        for account in report.accounts {
            let name = account.account
            let item = ActionMenuItem(title: "\(account.shortName) · \(account.emailOrPlaceholder)") { [weak self] in
                self?.use(name)
            }
            item.image = AccountBadge.image(for: account.account)
            item.state = account.active ? .on : .off
            menu.addItem(item)
            menu.addItem(disabledMenuItem("     " + usageLine(account)))
        }

        menu.addItem(.separator())
        let terminalItem = NSMenuItem(title: String(localized: "Abrir terminal com"), action: nil, keyEquivalent: "")
        let terminalMenu = NSMenu()
        let shortcuts = AppSettings.shared.values.claude.terminalShortcuts
        for account in report.accounts where account.email != nil {
            let name = account.account
            let shortcut = shortcuts[name].map { "\t\($0.display)" } ?? ""
            let item = ActionMenuItem(title: "\(account.shortName)\(shortcut)") { [weak self] in
                self?.openTerminal(for: name)
            }
            item.image = AccountBadge.image(for: name)
            terminalMenu.addItem(item)
        }
        terminalItem.submenu = terminalMenu
        terminalItem.image = NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
        menu.addItem(terminalItem)

        if let session = report.latestSession {
            menu.addItem(disabledMenuItem(String(localized: "Última conversa: ") + (session.workingDirectory as NSString).abbreviatingWithTildeInPath))
            let resumeItem = NSMenuItem(title: String(localized: "Retomar última conversa em"), action: nil, keyEquivalent: "")
            let resumeMenu = NSMenu()
            for account in report.accounts where account.email != nil {
                let name = account.account
                resumeMenu.addItem(ActionMenuItem(title: account.label) { [weak self] in
                    self?.use(name)
                    Terminal.run("\(CommandLineTool.shellCommand("cca")) resume \(name)")
                })
            }
            resumeItem.submenu = resumeMenu
            menu.addItem(resumeItem)
        }

        for account in report.accounts where account.email == nil {
            let name = account.account
            menu.addItem(ActionMenuItem(title: String(localized: "Entrar em \(account.label)…")) { [weak self] in
                self?.login(name)
            })
        }

        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: String(localized: "Gerenciar contas…")) { [weak self] in
            self?.onOpenSettings?()
        })
    }

    private func usageLine(_ account: ClaudeAccountSummary) -> String {
        guard account.email != nil else { return "—" }
        let fiveHour = account.fiveHour.currentPercent.map { "\($0)%" } ?? "?"
        let sevenDay = account.sevenDay.currentPercent.map { "\($0)%" } ?? "?"
        var line = String(localized: "5h \(fiveHour)\(resetSuffix(account.fiveHour.resetsAt)) · semana \(sevenDay)")
        if let fetchedAtMs = account.usageFetchedAtMs {
            line += " · \(Self.relativeAge(fetchedAtMs))"
        }
        return line
    }

    private func resetSuffix(_ isoDate: String?) -> String {
        guard let isoDate, let date = ClaudeUsageWindow.parseDate(isoDate), date > Date() else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return String(localized: " (zera \(formatter.string(from: date)))")
    }

    static func relativeAge(_ milliseconds: Double) -> String {
        let minutes = Int(Date().timeIntervalSince1970 - milliseconds / 1000) / 60
        if minutes < 1 { return String(localized: "agora") }
        if minutes < 60 { return String(localized: "há \(minutes) min") }
        if minutes < 1440 { return String(localized: "há \(minutes / 60) h") }
        return String(localized: "há \(minutes / 1440) d")
    }
}

enum Terminal {
    static func run(_ command: String) {
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let source = """
        tell application "Terminal"
            activate
            do script "\(escaped)"
        end tell
        """
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            NSLog("Toolbelt: Terminal script failed: \(error)")
        }
    }
}

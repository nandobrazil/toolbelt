import AppKit
import SwiftUI

struct WelcomeView: View {
    static let size = NSSize(width: 540, height: 740)

    @ObservedObject var settings: AppSettings
    @ObservedObject var bridge: SettingsBridge
    let onFinish: () -> Void
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                Section("O que você quer usar") {
                    ForEach(bridge.modules) { module in
                        ModuleToggle(settings: settings, module: module)
                    }
                }
                Section {
                    AccessibilityStatusRow(bridge: bridge)
                    Toggle("Abrir o Toolbelt ao iniciar o Mac", isOn: $launchAtLogin)
                        .toggleStyle(.switch)
                        .onChange(of: launchAtLogin) { _, enabled in
                            LaunchAtLogin.setEnabled(enabled)
                        }
                } footer: {
                    Text("A Acessibilidade deixa o Toolbelt colar por você, mover janelas e abrir os ícones escondidos. Nada do que você digita é lido ou enviado.")
                }
            }
            .formStyle(.grouped)
            Divider()
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(nsImage: ToolbeltIcon.image(isOpen: false, pointSize: 44))
                .renderingMode(.template)
                .foregroundStyle(Color.accentColor)
            Text("Boas-vindas ao Toolbelt")
                .font(.title.bold())
            Text("Ele mora na barra de menus, no ícone do cinto. Escolha o que ligar agora; tudo pode ser mudado depois nas Configurações.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 36)
        .padding(.top, 28)
        .padding(.bottom, 4)
    }

    private var footer: some View {
        HStack {
            Text("Clique no cinto para abrir o painel.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Começar", action: onFinish)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(16)
    }
}

final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private let bridge: SettingsBridge
    private var window: NSWindow?
    private var onFinish: (() -> Void)?

    init(bridge: SettingsBridge) {
        self.bridge = bridge
        super.init()
    }

    func show(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        let view = WelcomeView(settings: AppSettings.shared, bridge: bridge) { [weak self] in
            self?.window?.close()
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Toolbelt"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(WelcomeView.size)
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        let handler = onFinish
        onFinish = nil
        DispatchQueue.main.async { handler?() }
    }
}

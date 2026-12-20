import Carbon.HIToolbox
import SwiftUI

@MainActor final class AppModel: ObservableObject {
    static let shared = AppModel()
    let chat = ChatStore()
    let pages = PagesStore()
    let onboarding = OnboardingStore()
    @Published var page = "chat"
    @Published var settings = false
    @Published var otherService = false
    @Published var palette = false
    @Published var query = ""
    @Published var searching = false
    @Published var help = false
    @Published var pins: [String] = UserDefaults.standard.stringArray(forKey: "pinned") ?? [] {
        didSet { UserDefaults.standard.set(pins, forKey: "pinned") }
    }
    @Published var preview: String?
    @Published var renaming: ChatSummary?
    @Published var title = ""
    @Published var removing: ChatSummary?

    func show(_ page: String) { self.page = page; settings = false; palette = false; help = false; pages.setup = nil }
    func openSettings() { palette = false; help = false; pages.setup = nil; pages.detail = nil; settings = true }
    func showHelp() { palette = false; settings = false; pages.setup = nil; help = true }
}

struct SideItem: View {
    let title: String
    let icon: String
    var chosen = false
    var badge: Int?
    var hint: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon).frame(width: 18)
                Text(title).font(.sans(14.5, chosen ? .medium : .regular))
                Spacer()
                if let badge { Text("\(badge)").font(.sans(11.5, .semibold)).foregroundStyle(Palette.clayText).padding(.horizontal, 7).frame(height: 18).background(Palette.claySoft, in: squircle(8)) }
                if let hint { Text(hint).font(.mono(11)).foregroundStyle(Palette.faint) }
            }
            .padding(.horizontal, 12).frame(height: 42)
            .background(chosen ? Palette.card : .clear, in: squircle(15))
            .overlay(squircle(15).strokeBorder(chosen ? Palette.line : .clear))
            .shadow(color: .black.opacity(chosen ? 0.07 : 0), radius: 10, y: 5)
            .contentShape(squircle(15))
        }.buttonStyle(.plain)
    }
}

struct Sidebar: View {
    @ObservedObject var app: AppModel
    @ObservedObject var chat: ChatStore
    @FocusState private var finding: Bool

    /// Pinned chats first, each group newest first.
    private var listed: [ChatSummary] {
        let shown = chat.chats.filter { chat.search.isEmpty || $0.title.localizedCaseInsensitiveContains(chat.search) }
        return shown.filter { app.pins.contains($0.id) } + shown.filter { !app.pins.contains($0.id) }
    }

    private func when(_ milliseconds: Double) -> String {
        let date = Date(timeIntervalSince1970: milliseconds / 1000)
        if Date().timeIntervalSince(date) < 3600 { return "Just now" }
        if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.day().month())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Logo()
                Text("Edge").font(.serif(30))
            }.padding(EdgeInsets(top: 44, leading: 8, bottom: 22, trailing: 8))
            VStack(spacing: 5) {
                SideItem(title: "Models", icon: "cube", chosen: app.page == "models", badge: chat.models.isEmpty ? nil : chat.models.count, hint: "⌘1") { app.show("models") }
                SideItem(title: "Connections", icon: "powerplug", chosen: app.page == "connections", hint: "⌘2") { app.show("connections") }
                SideItem(title: "Chat", icon: "bubble.left", chosen: app.page == "chat", hint: "⌘3") { app.show("chat") }
            }
            HStack {
                Text("RECENT").font(.mono(11)).kerning(1.3)
                Spacer()
                Button { app.searching.toggle(); chat.search = "" } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.plain)
                    .keyboardShortcut("f").help("Search chats (⌘F)")
            }.foregroundStyle(Palette.faint).padding(EdgeInsets(top: 22, leading: 12, bottom: 8, trailing: 12))
            if app.searching {
                TextField("", text: $chat.search, prompt: Text("Search chats")).textFieldStyle(.plain).font(.sans(13))
                    .padding(.horizontal, 10).frame(height: 30).surface(Palette.card, radius: 10).padding(.bottom, 6)
                    .focused($finding).onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { finding = true } }.onExitCommand { app.searching = false; chat.search = "" }
            }
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(listed) { item in
                        Button { app.show("chat"); app.preview = nil; chat.open(item.id) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title).font(.sans(13.5, chat.selected == item.id ? .medium : .regular)).lineLimit(1)
                                HStack(spacing: 4) {
                                    if app.pins.contains(item.id) { Image(systemName: "pin.fill").font(.system(size: 9)) }
                                    Text(item.running ? "Replying…" : when(item.time.updated))
                                }.font(.sans(12)).foregroundStyle(Palette.faint)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                            .background(chat.selected == item.id ? Palette.chosen : .clear, in: squircle(13))
                            .contentShape(squircle(13))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(app.pins.contains(item.id) ? "Unpin" : "Pin") {
                                if app.pins.contains(item.id) { app.pins.removeAll { $0 == item.id } } else { app.pins.append(item.id) }
                            }
                            Button("Rename…") { app.title = item.title; app.renaming = item }
                            Button("Delete…", role: .destructive) { app.removing = item }
                        }
                    }
                    if chat.hasMore { Button("Show more") { chat.more() }.buttonStyle(EdgeButton(kind: .ghost, height: 30)) }
                }
            }
            HStack {
                Link(destination: URL(string: "https://docs.magnitude.dev")!) { Label("Docs", systemImage: "arrow.up.right") }
                    .font(.sans(13.5)).foregroundStyle(Palette.soft)
                Spacer()
                Button { app.openSettings() } label: { Image(systemName: "gearshape") }.buttonStyle(EdgeButton(height: 40, square: true)).help("Settings")
            }.padding(.top, 10).padding(.leading, 10)
        }
        .padding(.horizontal, 14).padding(.bottom, 16)
        .frame(width: 252).background(Palette.side)
        .overlay(alignment: .trailing) { Palette.line.frame(width: 1) }
    }
}

/// What is serving and how full memory is, on every page.
struct Footer: View {
    @ObservedObject var app: AppModel
    @ObservedObject var pages: PagesStore

    var body: some View {
        let serving = pages.models.first { $0.acquisitionState.residencyState?._tag == "Ready" }
        let memory = systemMemory()
        HStack(spacing: 10) {
            Circle().fill(serving == nil ? Palette.faint : Palette.sage).frame(width: 9, height: 9)
            if let serving {
                Text("Serving").foregroundStyle(Palette.soft)
                Text(serving.presentation.displayName).font(.sans(13, .medium))
            } else {
                Text("No model loaded").foregroundStyle(Palette.soft)
            }
            Spacer()
            MemoryBar(model: serving?.storageBytes ?? 0, used: memory.used, total: memory.total).frame(width: 96)
            Text("\(Int((memory.used / 1_073_741_824).rounded())) of \(Int(memory.total / 1_073_741_824)) GB in use").foregroundStyle(Palette.soft)
            Button("⌘K") { app.palette.toggle() }.buttonStyle(EdgeButton(height: 24)).keyboardShortcut("k")
        }
        .font(.sans(13)).padding(.horizontal, 20).frame(height: 48)
        .overlay(alignment: .top) { Palette.line.frame(height: 1) }
        .task { while !Task.isCancelled { await pages.refreshModels(); try? await Task.sleep(for: .seconds(5)) } }
    }
}

struct CommandPalette: View {
    @ObservedObject var app: AppModel
    @ObservedObject var chat: ChatStore
    @FocusState private var focused: Bool

    private var commands: [(String, String, () -> Void)] {
        var list: [(String, String, () -> Void)] = [
            ("New chat", "square.and.pencil", { chat.newChat(); app.show("chat") }),
            ("Models", "cube", { app.show("models") }),
            ("Connections", "powerplug", { app.show("connections") }),
            ("Settings", "gearshape", { app.openSettings() }),
            ("Keyboard shortcuts", "keyboard", { app.showHelp() }),
        ]
        if chat.loaded { list.append(("Stop the loaded model", "eject", { app.pages.act("StopActiveLocalModel", [:]) {} })) }
        list += app.pages.models.filter(\.usable).map { model in
            ("Load \(model.presentation.displayName)", "arrow.up.circle", { app.pages.act("LoadLocalModel", ["modelId": model.modelId]) {} })
        }
        list += chat.models.map { model in ("Chat with \(model.name)", "cpu", { chat.newChat(); chat.choose(model: model.id); app.show("chat") }) }
        list += chat.chats.map { item in (item.title, "bubble.left", { app.show("chat"); chat.open(item.id) }) }
        return app.query.isEmpty ? Array(list.prefix(9)) : Array(list.filter { $0.0.localizedCaseInsensitiveContains(app.query) }.prefix(9))
    }

    var body: some View {
        VStack(spacing: 4) {
            TextField("", text: $app.query, prompt: Text("Search commands, models and chats")).textFieldStyle(.plain).font(.sans(16))
                .padding(14).focused($focused)
                .onAppear { focused = true; app.query = "" }
                .onSubmit { let first = commands.first; app.palette = false; first?.2() }
                .onExitCommand { app.palette = false }
            ForEach(Array(commands.enumerated()), id: \.offset) { _, command in
                SideItem(title: command.0, icon: command.1) { app.palette = false; command.2() }
            }
        }
        .padding(10).frame(width: 520).surface(Palette.page, radius: 28).shadow(radius: 30)
    }
}

struct ShortcutSheet: View {
    private let shortcuts = [("Command palette", "⌘K"), ("Models", "⌘1"), ("Connections", "⌘2"), ("Chat", "⌘3"), ("Search chats", "⌘F"),
                             ("Stop the loaded model", "⌘."), ("Send a message", "↩"), ("New line", "⇧↩"), ("Quick Ask", "⌥⇧Space"), ("This list", "⌘/")]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Keyboard shortcuts").font(.serif(28))
            ForEach(shortcuts, id: \.0) { name, keys in
                HStack { Text(name).font(.sans(13.5)); Spacer(); Text(keys).font(.mono(11.5)).padding(.horizontal, 8).padding(.vertical, 2).surface(Palette.card, radius: 9) }
            }
        }.padding(22).frame(width: 340).surface(Palette.page, radius: 28)
        .background(Button("") { AppModel.shared.help = false }.keyboardShortcut(.cancelAction).opacity(0))
    }
}

struct Root: View {
    @ObservedObject var app: AppModel
    @ObservedObject var chat: ChatStore
    @ObservedObject var onboarding: OnboardingStore
    // Read here so a change redraws the whole window.
    @AppStorage("accent") private var accent = "Clay"
    @AppStorage("chatScale") private var chatScale = 1.0
    @AppStorage("reduceMotion") private var reduceMotion = false

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                Sidebar(app: app, chat: chat)
                VStack(spacing: 0) {
                    if app.otherService {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle")
                            Text("Magnitude is running. Edge and Magnitude share one folder and port, so don't use them at the same time. Quit both, then open only Edge.")
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button("Dismiss") { app.otherService = false }.buttonStyle(EdgeButton(kind: .ghost, height: 28))
                        }
                        .font(.sans(13)).foregroundStyle(Palette.clayText).padding(.horizontal, 20).padding(.vertical, 10).background(Palette.claySoft)
                    }
                    Group {
                        switch app.page {
                        case "models": ModelsPage(store: app.pages, chat: chat)
                        case "connections": ConnectionsPage(store: app.pages, chat: chat)
                        default: ChatView(store: chat, app: app)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    Footer(app: app, pages: app.pages)
                }
            }
            if onboarding.pending {
                OnboardingView(store: onboarding) { app.pages.tab = "Your models"; app.show("models") }
            }
            if app.settings || app.palette || app.help {
                Color.black.opacity(0.45).onTapGesture { app.settings = false; app.palette = false; app.help = false }
                if app.help { ShortcutSheet() }
                if app.settings { SettingsView(store: app.pages, chat: chat) { app.settings = false }.padding(48) }
                if app.palette { CommandPalette(app: app, chat: chat) }
            }
        }
        .background(Palette.page).foregroundStyle(Palette.text).font(.sans(14)).tint(Palette.clay)
        .id("\(accent)-\(chatScale)")
        .transaction { if reduceMotion { $0.animation = nil } }
        .ignoresSafeArea()
        .frame(minWidth: 1000, minHeight: 700)
        .task { await onboarding.load() }
        // The list changes when other clients chat too, so it is polled.
        .task { while !Task.isCancelled { await chat.refresh(); try? await Task.sleep(for: .seconds(5)) } }
        .alert("Rename chat", isPresented: Binding(get: { app.renaming != nil }, set: { if !$0 { app.renaming = nil } })) {
            TextField("Title", text: $app.title)
            Button("Rename") { if let item = app.renaming, !app.title.isEmpty { chat.rename(item, to: app.title) } }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete “\(app.removing?.title ?? "")”?", isPresented: Binding(get: { app.removing != nil }, set: { if !$0 { app.removing = nil } })) {
            Button("Delete", role: .destructive) { if let item = app.removing { chat.remove(item.id) } }
        } message: { Text("This can't be undone.") }
    }
}

/// The system-wide Option-Shift-Space panel: one question that starts a new chat.
@MainActor final class QuickAsk {
    static let shared = QuickAsk()
    private var panel: NSPanel?
    private let conversation = ChatStore()

    func register() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { QuickAsk.shared.toggle() }
            return noErr
        }, 1, &spec, nil, nil)
        var key: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey | shiftKey), EventHotKeyID(signature: 0x45444745, id: 1), GetApplicationEventTarget(), 0, &key)
    }

    func toggle() {
        if let panel, panel.isVisible { panel.orderOut(nil); return }
        let panel = self.panel ?? {
            let new = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 460), styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
            new.titleVisibility = .hidden
            new.titlebarAppearsTransparent = true
            new.level = .floating
            new.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            new.isReleasedWhenClosed = false
            new.center()
            return new
        }()
        // Each visit asks something new, except that a reply still being written is there to come back to.
        if !conversation.running { conversation.newChat() }
        panel.contentView = NSHostingView(rootView: QuickAskView(store: conversation))
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    func close() { panel?.orderOut(nil) }
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

/// One question and its follow-ups, saved as an ordinary chat.
struct QuickAskView: View {
    @ObservedObject var store: ChatStore

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Logo(size: 18)
                Text(store.currentModel?.name ?? "Reading models…").font(.sans(12, .medium)).foregroundStyle(Palette.soft)
                Spacer()
                if store.selected != nil { Button("New") { store.newChat() }.buttonStyle(EdgeButton(kind: .ghost, height: 26)) }
                Text("Esc to close").font(.sans(12)).foregroundStyle(Palette.faint)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(store.transcript) { message in MessageView(store: store, message: message, latest: false) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.defaultScrollAnchor(.bottom)
            if let error = store.error { Text(error).font(.sans(12.5)).foregroundStyle(Palette.clayText) }
            Composer(store: store, placeholder: store.selected == nil ? "Ask anything…" : "Ask a follow-up…")
        }
        .padding(16).frame(width: 620, height: 460)
        .background(Palette.page).foregroundStyle(Palette.text)
        .onExitCommand { QuickAsk.shared.close() }
        .task { await store.refresh() }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    static var open: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        applyAppearance()
        QuickAsk.shared.register()
        NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { await Service.shared.shutdown(); await MainActor.run { NSApp.reply(toApplicationShouldTerminate: true) } }
        return .terminateLater
    }

    @MainActor static func showWindow() {
        open?()
        NSApp.activate()
    }
}

struct TrayMenu: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var app: AppModel
    @ObservedObject var pages: PagesStore

    private func show(_ page: String) {
        app.show(page)
        openWindow(id: "main")
        NSApp.activate()
    }

    var body: some View {
        let serving = app.pages.models.first { $0.acquisitionState.residencyState?._tag == "Ready" }
        Text(app.pages.models.isEmpty ? "Service starting…" : "Service running")
        Text(serving.map { "Serving \($0.presentation.displayName)" } ?? "No model loaded")
        Divider()
        Button("Quick Ask") { QuickAsk.shared.toggle() }.keyboardShortcut(.space, modifiers: [.option, .shift])
        Button("Open Edge") { show("chat") }
        Button("Models") { show("models") }
        Button("Settings") { show("chat"); app.openSettings() }
        Button("Stop Model") { app.pages.act("StopActiveLocalModel", [:]) {} }
        Divider()
        Button("Quit Edge") { NSApp.terminate(nil) }
    }
}

struct MainWindow: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Root(app: .shared, chat: AppModel.shared.chat, onboarding: AppModel.shared.onboarding)
            .onAppear { Delegate.open = { openWindow(id: "main") } }
    }
}

@main struct EdgeMacApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate

    // Before the first view resolves a font.
    init() { registerFonts() }

    var body: some Scene {
        Window("Edge", id: "main") { MainWindow() }
            .defaultSize(width: 1280, height: 860)
            .windowStyle(.hiddenTitleBar)
            .commands {
                CommandGroup(replacing: .help) {
                    Button("Keyboard Shortcuts") { AppModel.shared.showHelp() }.keyboardShortcut("/")
                }
                CommandGroup(after: .toolbar) {
                    Button("Stop the Loaded Model") { AppModel.shared.pages.act("StopActiveLocalModel", [:]) {} }.keyboardShortcut(".")
                }
                CommandGroup(after: .sidebar) {
                    Button("Models") { AppModel.shared.show("models") }.keyboardShortcut("1")
                    Button("Connections") { AppModel.shared.show("connections") }.keyboardShortcut("2")
                    Button("Chat") { AppModel.shared.show("chat") }.keyboardShortcut("3")
                }
                CommandGroup(replacing: .newItem) {
                    Button("New Chat") { AppModel.shared.show("chat"); AppModel.shared.chat.newChat() }.keyboardShortcut("n")
                }
                CommandGroup(replacing: .appSettings) {
                    Button("Settings…") { AppModel.shared.openSettings() }.keyboardShortcut(",")
                }
            }
        WindowGroup("Model versions", id: "versions", for: String.self) { $modelId in
            if let modelId { VersionsView(modelId: modelId, pages: AppModel.shared.pages) }
        }
        .defaultSize(width: 1080, height: 660)
        MenuBarExtra("Edge", systemImage: "cpu") { TrayMenu(app: .shared, pages: AppModel.shared.pages) }
    }
}

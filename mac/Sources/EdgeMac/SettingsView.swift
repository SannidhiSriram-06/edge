import ServiceManagement
import SwiftUI

private let tabs = [("General", "gearshape"), ("Chat", "bubble.left"), ("Storage", "externaldrive"), ("Network", "wifi"), ("Usage", "chart.bar"), ("About", "info.circle")]

/// The settings window, shown over whichever page is open.
struct SettingsView: View {
    @ObservedObject var store: PagesStore
    @ObservedObject var chat: ChatStore
    let close: () -> Void
    @AppStorage("appearance") private var appearance = "System"
    @AppStorage("accent") private var accent = "Clay"
    @AppStorage("chatScale") private var chatScale = 1.0
    @AppStorage("reduceMotion") private var reduceMotion = false
    @StateObject private var flags = Toggles()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings").font(.serif(36))
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }.buttonStyle(EdgeButton(kind: .ghost, height: 42, square: true)).keyboardShortcut(.cancelAction)
            }.padding(EdgeInsets(top: 22, leading: 32, bottom: 16, trailing: 24))
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 5) {
                    ForEach(tabs, id: \.0) { name, icon in
                        SideItem(title: name, icon: icon, chosen: store.settingsTab == name) { store.settingsTab = name }
                    }
                }.frame(width: 188).padding(.leading, 16)
                ScrollView {
                    VStack(spacing: 16) { content }.padding(.trailing, 32).padding(.leading, 8).padding(.bottom, 24)
                }
            }
        }
        .frame(maxWidth: 980, maxHeight: 660)
        .background(Palette.page).clipShape(squircle(36)).overlay(squircle(36).strokeBorder(Palette.line))
        .task { await store.refreshSettings(); await store.refreshModels() }
        .onDisappear { store.revealed = []; store.keyNotice = nil; store.tavilyKey = ""; store.factKey = "" }
        .confirmationDialog("Delete every chat?", isPresented: $flags.confirm) {
            Button("Delete all", role: .destructive) { chat.removeAll() }
        } message: { Text("This can't be undone.") }
    }

    @ViewBuilder private var content: some View {
        switch store.settingsTab {
        case "General":
            machine
            group {
                row("Theme", "Edge follows your Mac unless you pick one.") {
                    Segmented(options: ["System", "Light", "Dark"], choice: Binding(get: { appearance }, set: { appearance = $0; applyAppearance() }))
                }
                row("Accent", "The one colour that marks what you can act on.") {
                    Segmented(options: ["Clay", "Olive", "Fig"], choice: $accent)
                }
                row("Chat text size", "\(Int((chatScale * 100).rounded()))%") {
                    Slider(value: $chatScale, in: 0.9...1.3, step: 0.05).frame(width: 180)
                }
                row("Reduce motion", "Turns off animations here, whatever your Mac says.") {
                    Toggle("", isOn: $reduceMotion).toggleStyle(.switch).tint(Palette.clay).labelsHidden()
                }
                row("Launch at login", "Starts Edge when you sign in to your Mac.") {
                    Toggle("", isOn: Binding(get: { SMAppService.mainApp.status == .enabled }, set: { on in
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                        catch { store.error = error.localizedDescription }
                        store.objectWillChange.send()
                    })).toggleStyle(.switch).tint(Palette.clay).labelsHidden()
                }
                row("Hugging Face", store.account?.username.map { "Signed in as \($0)" } ?? "Not signed in") {
                    if store.account?.username != nil {
                        Button("Sign out") { store.act("SignOutOfHuggingFace", [:]) { await store.refreshSettings() } }.buttonStyle(EdgeButton())
                    } else if store.account?._tag == "SigningIn" {
                        Button("Cancel") { store.act("CancelHuggingFaceSignIn", [:]) { await store.refreshSettings() } }.buttonStyle(EdgeButton())
                    } else {
                        Button("Sign in") { store.signIn() }.buttonStyle(EdgeButton())
                    }
                }
                row("Unload idle models", "Frees memory after a model sits unused.") {
                    Picker("", selection: Binding(get: { store.idleMinutes ?? 0 }, set: { minutes in
                        store.act("SetModelIdleTimeout", ["minutes": minutes > 0 ? minutes as Any : NSNull()]) { await store.refreshSettings() }
                    })) {
                        ForEach(Array(Set([5, 15, 30, 60, 240, store.idleMinutes ?? 60])).sorted(), id: \.self) { Text("\($0) minutes").tag($0) }
                        Text("Never").tag(0)
                    }.labelsHidden().fixedSize()
                }
            }
            if let error = store.error { Text(error).font(.sans(13)).foregroundStyle(Palette.clayText) }
        case "Chat":
            group {
                keyRow(id: "tavily", title: "Web search key (Tavily)", saved: store.savedTavily,
                       empty: "Add a Tavily API key to search the web while chatting.", draft: $store.tavilyKey,
                       save: { store.saveTavily(store.tavilyKey) }, remove: { store.saveTavily(nil) })
                keyRow(id: "exa", title: "Fact check key (Exa)", saved: store.factConfigured ? (savedExaKey() ?? "") : nil,
                       empty: "Add an Exa API key to check answers against the web.", draft: $store.factKey,
                       save: { store.saveExa(store.factKey) }, remove: { store.saveExa(nil) })
                if let notice = store.keyNotice {
                    Text(notice).font(.sans(13)).foregroundStyle(Palette.clayText).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.vertical, 12)
                }
                row("Delete all chats", "Removes the whole history from this Mac.") {
                    Button("Delete…") { flags.confirm = true }.buttonStyle(EdgeButton())
                }
            }
            ChatSettings(store: chat).frame(height: 420).scrollContentBackground(.hidden)
        case "Storage":
            storageSettings
        case "Network":
            networkSettings
        case "Usage":
            HStack {
                Segmented(options: ["Today", "AllTime"], choice: $store.period)
                Spacer()
                if let models = store.usage?.models, !models.isEmpty || !store.usageModel.isEmpty {
                    Picker("", selection: $store.usageModel) {
                        Text("All models").tag("")
                        ForEach(models, id: \.id) { model in Text(name(model.id)).tag(model.id) }
                        if !store.usageModel.isEmpty && !models.contains(where: { $0.id == store.usageModel }) { Text(name(store.usageModel)).tag(store.usageModel) }
                    }.labelsHidden().fixedSize()
                }
            }.task(id: store.period + store.usageModel) { await store.refreshUsage() }
            if let days = store.usage?.dailyActivity, !days.isEmpty { activity(days) }
            if let usage = store.usage {
                group {
                    if usage._tag == "Unavailable" { row("Unavailable", usage.message ?? "") { EmptyView() } } else {
                        stat("Requests", "\(usage.requests ?? 0)")
                        stat("Input tokens", "\(usage.inputTokens ?? 0)")
                        stat("Cached input", "\(usage.cachedInputTokens ?? 0)")
                        stat("Output tokens", "\(usage.outputTokens ?? 0)")
                        stat("Speed", usage.tokensPerSecond.map { String(format: "%.1f tok/s", $0) } ?? "–")
                        stat("Time to first token", usage.timeToFirstTokenMs.map { String(format: "%.0f ms", $0) } ?? "–")
                    }
                }
            }
        default:
            group {
                row("Edge \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")", "The native Mac app. Models and chats stay on this Mac.") { Logo() }
            }
        }
    }

    private func name(_ model: String) -> String { chat.models.first { $0.id == model }?.name ?? (model as NSString).lastPathComponent }

    private func activity(_ days: [Usage.Day]) -> some View {
        let shown = Array(days.suffix(60)), top = Double(max(shown.map(\.totalTokens).max() ?? 1, 1))
        return VStack(alignment: .leading, spacing: 8) {
            Text("TOKENS PER DAY").font(.mono(11)).kerning(1.3).foregroundStyle(Palette.faint)
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(shown, id: \.date) { day in
                    squircle(3).fill(Palette.clay).frame(maxWidth: 18).frame(height: max(2, 90 * Double(day.totalTokens) / top))
                        .help("\(day.date): \(day.totalTokens.formatted()) tokens")
                }
                Spacer(minLength: 0)
            }.frame(height: 90, alignment: .bottom)
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading).card(26)
    }

    private func gigabytes(_ bytes: Double?) -> Int { Int(((bytes ?? 0) / 1_073_741_824).rounded()) }

    @ViewBuilder private var storageSettings: some View {
        if let storage = store.storage {
            group {
                row("Model folder", storage.path) {
                    Button("Show") { NSWorkspace.shared.open(URL(fileURLWithPath: storage.path)) }.buttonStyle(EdgeButton())
                    Button("Change…") { chooseDirectory { store.act("SetModelStorage", ["path": $0]) { await store.refreshSettings() } } }.buttonStyle(EdgeButton())
                    if storage.source != "Default" {
                        Button("Use default") { store.act("SetModelStorage", [:]) { await store.refreshSettings() } }.buttonStyle(EdgeButton())
                    }
                }
                if storage.source != "Default" {
                    row("Moving existing models", "mv \"\(storage.defaultPath)/\"* \"\(storage.path)/\"") {
                        Button("Copy") { copyToPasteboard("mv \"\(storage.defaultPath)/\"* \"\(storage.path)/\"") }.buttonStyle(EdgeButton())
                    }
                }
                if let warning = storage.warning { row("Note", warning) { EmptyView() } }
            }
        }
        group {
            ForEach(store.locations) { location in
                row(["HuggingFaceCache": "Hugging Face cache", "LmStudio": "LM Studio", "LlamaCpp": "llama.cpp", "Ollama": "Ollama"][location.kind] ?? "Folder", location.paths.map { "\($0.path)\($0.state == "Found" ? "" : " (\($0.state == "NotFound" ? "not found" : "unreadable"))")" }.joined(separator: "\n")) {
                    if location.automatic {
                        Toggle("", isOn: Binding(get: { location.enabled }, set: { on in
                            store.act("SetModelLocationEnabled", ["kind": location.kind, "enabled": on]) { await store.refreshSettings() }
                        })).toggleStyle(.switch).tint(Palette.clay).labelsHidden()
                    } else {
                        Button("Remove") { store.act("RemoveModelFolder", ["path": location.paths.first?.path ?? ""]) { await store.refreshSettings() } }.buttonStyle(EdgeButton())
                    }
                }
            }
            row("Add a folder", "Edge also looks here for GGUF models.") {
                Button("Choose…") { chooseDirectory { store.act("AddModelFolder", ["path": $0]) { await store.refreshSettings() } } }.buttonStyle(EdgeButton())
            }
        }
        group {
            row("Memory limit", "The most unified memory models may use.") {
                Picker("", selection: Binding(get: { gigabytes(store.limits?.host?.maxBytes) }, set: { value in
                    let change: [String: Any] = value == 0 ? [:] : ["host": ["maxBytes": value * 1_073_741_824]]
                    store.act("SetMemoryLimits", change) { await store.refreshSettings() }
                })) {
                    Text("Automatic").tag(0)
                    ForEach(Array(Set(Array(stride(from: 4, through: max(4, gigabytes(systemMemory().total) - 2), by: 2)) + [gigabytes(store.limits?.host?.maxBytes)])).sorted().filter { $0 > 0 }, id: \.self) { Text("\($0) GB").tag($0) }
                }.labelsHidden().fixedSize()
            }
            if let devices = store.hardware?.accelerators, devices.flatMap(\.executors).count > 1, let gpu = store.gpu {
                row("GPU selection", "Automatic uses the best device.") {
                    Toggle("Automatic", isOn: Binding(get: { gpu.mode == "automatic" }, set: { automatic in
                        store.act("SetGpuDevices", ["mode": automatic ? "automatic" : "custom", "deviceIds": automatic ? [] : gpu.deviceIds]) { await store.refreshSettings() }
                    })).toggleStyle(.switch).tint(Palette.clay)
                }
                ForEach(devices.flatMap(\.executors), id: \.deviceId) { executor in
                    row(executor.deviceId, executor.backend) {
                        Toggle("", isOn: Binding(get: { gpu.deviceIds.contains(executor.deviceId) }, set: { on in
                            let next = on ? gpu.deviceIds + [executor.deviceId] : gpu.deviceIds.filter { $0 != executor.deviceId }
                            if !next.isEmpty { store.act("SetGpuDevices", ["mode": "custom", "deviceIds": next]) { await store.refreshSettings() } }
                        })).labelsHidden().disabled(gpu.mode == "automatic")
                    }
                }
            }
        }
        if let error = store.error { Text(error).font(.sans(13)).foregroundStyle(Palette.clayText) }
    }

    @ViewBuilder private var networkSettings: some View {
        if let network = store.network {
            group {
                row("Network access", "Let other devices use this Mac's models.") { flag(network.enabled, "enabled") }
                row("Require an API key", "Other devices must send the key.") { flag(network.requireApiKey, "requireApiKey") }
                row("Web app for other devices", "Serve Edge's chat page to browsers on your network.") { flag(network.remoteApp, "remoteApp") }
                row("Listen on", "Which of this Mac's addresses accept connections.") {
                    Picker("", selection: Binding(get: { network.bind ?? "" }, set: { address in
                        let bind: [String: Any] = address.isEmpty ? ["_tag": "AllInterfaces"] : ["_tag": "Address", "address": address]
                        store.act("SetNetworkAccess", ["bind": bind]) { await store.refreshSettings() }
                    })) {
                        Text("All addresses").tag("")
                        ForEach(network.interfaces, id: \.address) { Text("\($0.address) (\($0.kind))").tag($0.address) }
                    }.labelsHidden().fixedSize()
                }
                if let key = network.apiKey {
                    row("API key", store.showKey ? key : "••••••••••••") {
                        Button(store.showKey ? "Hide" : "Show") { store.showKey.toggle() }.buttonStyle(EdgeButton())
                        Button("Copy") { copyToPasteboard(key) }.buttonStyle(EdgeButton())
                        Button("New key") { store.act("RegenerateNetworkApiKey", [:]) { await store.refreshSettings() } }.buttonStyle(EdgeButton())
                    }
                }
                ForEach(network.reachableAddresses, id: \.self) { address in
                    row("Reachable at", "http://\(address):\(network.port)/inference/v1") {
                        Button("Copy") { copyToPasteboard("http://\(address):\(network.port)/inference/v1") }.buttonStyle(EdgeButton())
                    }
                }
                row("On this Mac", "http://127.0.0.1:\(network.port)/inference/v1") {
                    Button("Copy") { copyToPasteboard("http://127.0.0.1:\(network.port)/inference/v1") }.buttonStyle(EdgeButton())
                }
                if network.pending { row("Restart needed", "Quit and reopen Edge to apply these changes.") { EmptyView() } }
                if let warning = network.warning { row("Note", warning) { EmptyView() } }
            }
        }
        if let error = store.error { Text(error).font(.sans(13)).foregroundStyle(Palette.clayText) }
    }

    private func chooseDirectory(_ chosen: (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { chosen(url.path) }
    }

    /// A saved key can be shown, copied, replaced or removed.
    private func keyRow(id: String, title: String, saved: String?, empty: String, draft: Binding<String>,
                        save: @escaping () -> Void, remove: @escaping () -> Void) -> some View {
        let shown = store.revealed.contains(id)
        return VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.sans(15, .medium))
            if let saved {
                HStack(spacing: 8) {
                    Text(saved.isEmpty ? "Saved, but it can't be read back." : shown ? saved : masked(saved))
                        .font(.mono(12.5)).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if !saved.isEmpty {
                        Button(shown ? "Hide" : "Show") { if shown { store.revealed.remove(id) } else { store.revealed.insert(id) } }.buttonStyle(EdgeButton(height: 30))
                        Button("Copy") { copyToPasteboard(saved) }.buttonStyle(EdgeButton(height: 30))
                    }
                    Button("Remove", action: remove).buttonStyle(EdgeButton(height: 30))
                }
            } else {
                Text(empty).font(.sans(13)).foregroundStyle(Palette.soft)
            }
            HStack(spacing: 8) {
                SecureField("", text: draft, prompt: Text(saved == nil ? "Paste your key" : "Paste a new key to replace it"))
                    .textFieldStyle(.roundedBorder).onSubmit { if !draft.wrappedValue.isEmpty { save() } }
                Button("Save", action: save).buttonStyle(EdgeButton(kind: .primary, height: 30)).disabled(draft.wrappedValue.isEmpty)
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .overlay(alignment: .bottom) { Palette.line.frame(height: 1) }
    }

    private var machine: some View {
        HStack(spacing: 18) {
            Image(systemName: "laptopcomputer").font(.system(size: 24)).foregroundStyle(Palette.soft).frame(width: 60, height: 60).background(Palette.inset, in: squircle(18))
            VStack(alignment: .leading) {
                Text("Your Mac").font(.serif(26))
                Text([store.hardware?.productName, store.hardware?.processor].compactMap { $0 }.joined(separator: " · ")).font(.sans(13.5)).foregroundStyle(Palette.soft)
            }
            Spacer()
            figure("Memory", "\(Int(systemMemory().total / 1_073_741_824)) GB")
            figure("Free disk", freeDisk())
        }.padding(20).card(26)
    }

    private func figure(_ title: String, _ value: String) -> some View {
        VStack(alignment: .trailing) {
            Text(title).font(.sans(12)).foregroundStyle(Palette.faint)
            Text(value).font(.serif(30))
        }
    }

    private func freeDisk() -> String {
        let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage.map { "\($0 / 1_000_000_000) GB" } ?? "–"
    }

    private func flag(_ value: Bool, _ key: String) -> some View {
        Toggle("", isOn: Binding(get: { value }, set: { next in
            store.act("SetNetworkAccess", [key: next]) { await store.refreshSettings() }
        })).toggleStyle(.switch).tint(Palette.clay).labelsHidden()
    }

    private func group<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(spacing: 0) { rows() }.card(26).clipShape(squircle(26))
    }

    private func row<Trailing: View>(_ title: String, _ detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.sans(15, .medium))
                Text(detail).font(.sans(13)).foregroundStyle(Palette.soft).textSelection(.enabled)
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .overlay(alignment: .bottom) { Palette.line.frame(height: 1) }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        row(title, "") { Text(value).font(.mono(14)) }
    }
}

@MainActor func applyAppearance() {
    switch UserDefaults.standard.string(forKey: "appearance") {
    case "Light": NSApp.appearance = NSAppearance(named: .aqua)
    case "Dark": NSApp.appearance = NSAppearance(named: .darkAqua)
    default: NSApp.appearance = nil
    }
}

import SwiftUI

@MainActor final class PagesStore: ObservableObject {
    @Published var models: [LocalModel] = []
    @Published var hardware: Hardware?
    @Published var usage: Usage?
    @Published var period = "Today"
    @Published var idleMinutes: Int?
    @Published var network: NetworkAccess?
    @Published var storage: ModelStorage?
    @Published var account: HuggingFaceAccount?
    @Published var error: String?
    @Published var tab = "Your models"
    @Published var search = ""
    @Published var removing: LocalModel?
    @Published var detail: String?
    @Published var lab = ""
    @Published var usOnly = false
    @Published var exploreQuery = ""
    @Published var recommended: [Recommendations.Model] = []
    @Published var usageModel = ""
    @Published var gpu: GpuDevices?
    @Published var limits: MemoryLimits?
    @Published var locations: [ModelLocations.Location] = []
    @Published var factConfigured = false
    @Published var factKey = ""
    @Published var tavilyKey = ""
    @Published var savedTavily = TavilyKey.value
    @Published var revealed: Set<String> = []
    @Published var keyNotice: String?
    func saveTavily(_ key: String?) {
        let key = key?.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try TavilyKey.save(key)
            keyNotice = key == nil ? "Tavily key removed." : "Tavily key saved."
            tavilyKey = ""
        } catch { keyNotice = "The Tavily key wasn't saved: \(error.localizedDescription)" }
        savedTavily = TavilyKey.value
        revealed.remove("tavily")
    }

    /// Saves or removes the fact-check key, and says whether the service took it.
    func saveExa(_ key: String?) {
        let key = key?.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                try await Service.shared.call("SetFactCheckKey", ["key": key as Any? ?? NSNull()])
                keyNotice = key == nil ? "Exa key removed." : "Exa key saved."
                factKey = ""
            } catch { keyNotice = "The Exa key wasn't saved: \(error.localizedDescription)" }
            revealed.remove("exa")
            await refreshSettings()
        }
    }
    @Published var showKey = false
    @Published var connectModel = ""
    @Published var installSkill = false
    @Published var setup: (harness: String, value: HarnessSetup)?
    @Published var notice: String?

    func connect(_ harness: String) {
        var payload: [String: Any] = ["harness": harness, "installSkill": installSkill]
        if !connectModel.isEmpty { payload["model"] = connectModel }
        Task {
            await load {
                struct Outcome: Decodable {
                    struct Companion: Decodable { let name: String; let securityNotice: String; let activationInstructions: String? }
                    let companion: Companion?
                }
                let outcome: Outcome = try await Service.shared.query("ConnectHarness", payload)
                notice = outcome.companion.map { [$0.name, $0.securityNotice, $0.activationInstructions].compactMap { $0 }.joined(separator: "\n") }
            }
        }
    }

    /// The prompt and command that set this agent up on the computer it runs on.
    func describeSetup(_ harness: String, model: String, origin: String, remote: Bool) {
        Task {
            await load {
                let value: HarnessSetup = try await Service.shared.query("DescribeHarnessSetup",
                    ["harness": harness, "model": model, "platform": "darwin", "origin": origin, "remote": remote])
                setup = (harness, value)
            }
        }
    }
    @Published var harnesses: [HarnessSnapshot.Harness] = []
    @Published var connectionsMessage: String? = "Looking for agents on your Mac…"
    @Published var settingsTab = "General"

    func watchConnections() async {
        await load {
            for try await snapshot in Service.shared.subscribe("WatchHarnessConnections", as: HarnessSnapshot.self) {
                harnesses = snapshot.connections ?? []
                connectionsMessage = snapshot.message
            }
        }
    }

    private func load(_ work: () async throws -> Void) async {
        do { try await work() } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private var pollError: String?

    func refreshModels() async {
        do {
            let catalog: Catalog = try await Service.shared.query("GetModelCatalog")
            models = catalog.models?.map(\.product) ?? []
            hardware = try await Service.shared.query("GetLocalInferenceEnvironment")
            if error == pollError { error = nil }
            pollError = nil
        } catch {
            if Task.isCancelled { return }
            pollError = error.localizedDescription
            self.error = pollError
        }
    }

    func refreshUsage() async {
        await load {
            var payload: [String: Any] = ["period": period, "timeZone": TimeZone.current.identifier]
            if !usageModel.isEmpty { payload["model"] = usageModel }
            usage = try await Service.shared.query("GetServingUsage", payload)
        }
    }

    func refreshSettings() async {
        await load {
            let timeout: IdleTimeout = try await Service.shared.query("GetModelIdleTimeout")
            idleMinutes = timeout.minutes
            network = try await Service.shared.query("GetNetworkAccess")
            storage = try await Service.shared.query("GetModelStorage")
            account = try await Service.shared.query("GetHuggingFaceAccount")
            gpu = try await Service.shared.query("GetGpuDevices")
            limits = try await Service.shared.query("GetMemoryLimits")
            locations = (try await Service.shared.query("ListModelLocations", as: ModelLocations.self)).locations
            struct Status: Decodable { let configured: Bool }
            factConfigured = (try await Service.shared.query("GetFactCheckStatus", as: Status.self)).configured
        }
    }

    /// Opens the browser for Hugging Face and waits for the service to receive the redirect.
    func signIn() {
        Task {
            await load {
                let start: BrowserSignIn = try await Service.shared.query("StartHuggingFaceSignIn")
                guard let url = URL(string: start.authorizationUrl), url.scheme == "https" else { throw ServiceError(message: "Hugging Face gave no sign-in page.") }
                NSWorkspace.shared.open(url)
                for _ in 0..<150 {
                    try await Task.sleep(for: .seconds(2))
                    account = try await Service.shared.query("GetHuggingFaceAccount")
                    if account?._tag != "SigningIn" { break }
                }
            }
        }
    }

    func act(_ tag: String, _ payload: [String: Any], then: @escaping () async -> Void) {
        error = nil
        Task {
            await load { try await Service.shared.call(tag, payload) }
            await then()
        }
    }
}

struct ModelsPage: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var store: PagesStore
    @ObservedObject var chat: ChatStore

    private var installed: [LocalModel] { store.models.filter(\.usable) }
    private var serving: LocalModel? { installed.first { $0.acquisitionState.residencyState?._tag == "Ready" } }
    private var listed: [LocalModel] {
        let all = store.tab == "Explore"
            ? store.models.filter { $0.acquisitionState._tag == "NotInstalled" }
            : store.models.filter { $0.acquisitionState._tag != "NotInstalled" }
        return all.filter {
            (store.search.isEmpty || $0.presentation.displayName.localizedCaseInsensitiveContains(store.search))
                && (store.lab.isEmpty || $0.presentation.developer?.name == store.lab)
                && (!store.usOnly || $0.presentation.developer?.country == "US")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageTitle(title: "Models", subtitle: installed.isEmpty ? "Nothing downloaded yet." : "\(installed.count) downloaded, ready to load.") {
                    Segmented(options: ["Your models", "Explore"], choice: $store.tab)
                }
                if let serving, store.tab != "Explore" { hero(serving) }
                if store.tab == "Explore" {
                    HuggingFaceSearch(pages: store)
                    recommendations
                }
                if onBattery() && store.tab != "Explore" {
                    Label("On battery: loading a large model drains it quickly.", systemImage: "battery.50").font(.sans(12.5)).foregroundStyle(Palette.soft)
                }
                HStack {
                    if let hardware = store.hardware, let memory = hardware.totalSystemMemoryBytes {
                        Pill(text: "\(hardware.productName ?? "This Mac") · \(hardware.processor ?? "") · \(Int(memory / 1_073_741_824)) GB memory", icon: "laptopcomputer")
                    }
                    Spacer()
                    Menu {
                        Picker("Lab", selection: $store.lab) {
                            Text("Any lab").tag("")
                            ForEach(Array(Set(store.models.compactMap { $0.presentation.developer?.name })).sorted(), id: \.self) { Text($0).tag($0) }
                        }
                        Toggle("US developers only", isOn: $store.usOnly)
                    } label: { Image(systemName: "line.3.horizontal.decrease").foregroundStyle(store.lab.isEmpty && !store.usOnly ? Palette.soft : Palette.clayText) }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help("Filter")
                    TextField("", text: $store.search, prompt: Text("Search models")).textFieldStyle(.plain).font(.sans(13.5))
                        .padding(.horizontal, 12).frame(width: 220, height: 34).surface(Palette.card, radius: 12)
                }
                if let error = store.error { Label(error, systemImage: "exclamationmark.triangle").font(.sans(13)).foregroundStyle(Palette.clayText) }
                if !listed.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(listed.enumerated()), id: \.element.id) { index, model in
                            if index > 0 { Palette.line.frame(height: 1) }
                            row(model)
                        }
                    }.card().clipShape(squircle(28))
                }
            }.padding(EdgeInsets(top: 30, leading: 40, bottom: 30, trailing: 40))
        }
        // Polled while the page is open: downloads and loading report progress through the catalog.
        .task { while !Task.isCancelled { await store.refreshModels(); try? await Task.sleep(for: .seconds(2)) } }
        .confirmationDialog("Remove \(store.removing?.presentation.displayName ?? "")?", isPresented: Binding(get: { store.removing != nil }, set: { if !$0 { store.removing = nil } })) {
            Button("Remove", role: .destructive) { if let model = store.removing { act("RemoveLocalModel", model) } }
        } message: { Text("Edge's downloaded copy is deleted. Files in other apps' folders are not touched.") }
    }

    @ViewBuilder private var recommendations: some View {
        let picks = store.recommended.compactMap { pick in store.models.first { $0.modelId == pick.chosen && $0.acquisitionState._tag == "NotInstalled" } }.prefix(3)
        Text("RECOMMENDED FOR YOUR MAC").font(.mono(11.5)).kerning(1.4).foregroundStyle(Palette.soft)
            .task {
                if store.recommended.isEmpty, let list: Recommendations = try? await Service.shared.query("GetRecommendations", timeout: 180) { store.recommended = list.models }
            }
        if !picks.isEmpty { VStack(spacing: 0) { ForEach(Array(picks)) { row($0) } }.card().clipShape(squircle(28)) }
    }

    private func act(_ tag: String, _ model: LocalModel) {
        store.act(tag, ["modelId": model.modelId]) { await store.refreshModels() }
    }

    private func useInChat(_ model: LocalModel) {
        chat.newChat()
        chat.choose(model: model.modelId)
        AppModel.shared.page = "chat"
    }

    private func hero(_ model: LocalModel) -> some View {
        let memory = systemMemory()
        return VStack(alignment: .leading, spacing: 18) {
            Pill(text: "Serving now", dot: Palette.sage, fill: Palette.sageSoft, ink: Palette.sageText)
            HStack(alignment: .lastTextBaseline) {
                Text(model.presentation.displayName).font(.serif(36))
                Spacer()
                Text(formatBytes(model.storageBytes)).font(.serif(40))
            }
            MemoryBar(model: model.storageBytes, used: memory.used, total: memory.total, height: 14)
            Text("Model \(formatBytes(model.storageBytes)) · \(formatBytes(memory.used)) of \(formatBytes(memory.total)) in use").font(.sans(12.5)).foregroundStyle(Palette.soft)
            HStack(spacing: 10) {
                Button { useInChat(model) } label: { Label("Chat with it", systemImage: "bubble.left") }.buttonStyle(EdgeButton(kind: .primary, height: 44))
                Button { act("StopLocalModel", model) } label: { Label("Stop", systemImage: "stop") }.buttonStyle(EdgeButton(height: 44))
            }
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading).card(32)
    }

    private func row(_ model: LocalModel) -> some View {
        HStack(spacing: 16) {
            Text(String(model.presentation.displayName.prefix(1))).font(.serif(24)).foregroundStyle(Palette.clayText)
                .frame(width: 48, height: 48).background(Palette.claySoft, in: squircle(16))
            VStack(alignment: .leading, spacing: 3) {
                Text(model.presentation.displayName).font(.sans(15.5, .medium))
                Text([model.presentation.variantLabel, model.servingState.assessment?.served?.contextLength.map { "\(contextLabel($0)) context" },
                      model.servingState.assessment?.wordsPerSecond.map { "~\($0) words/s" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.mono(12)).foregroundStyle(Palette.faint)
                if let failure = model.failureText {
                    Text(failure).font(.sans(12.5)).foregroundStyle(Palette.clayText).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Text(formatBytes(model.storageBytes > 0 ? model.storageBytes : model.acquisitionState.progress?.totalBytes ?? 0)).font(.mono(13)).foregroundStyle(Palette.soft).frame(width: 80, alignment: .leading)
            Group { if let assessment = model.servingState.assessment { FitPill(fit: Fit(assessment, unifiedBytes: store.hardware?.unifiedGpuCapacityBytes)) } }.frame(width: 130, alignment: .leading)
            HStack(spacing: 8) { actions(model) }.frame(width: 190, alignment: .trailing)
            Button { openWindow(id: "versions", value: model.modelId) } label: { Image(systemName: "square.stack") }
                .buttonStyle(EdgeButton(kind: .ghost, height: 34, square: true)).help("All versions and how they load on this Mac")
            Button { store.detail = model.modelId } label: { Image(systemName: "info.circle") }
                .buttonStyle(EdgeButton(kind: .ghost, height: 34, square: true)).help("Details")
                .popover(isPresented: Binding(get: { store.detail == model.modelId }, set: { if !$0 { store.detail = nil } })) {
                    ModelDetail(pages: store, model: model)
                }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .help(model.presentation.description ?? "")
    }

    @ViewBuilder private func actions(_ model: LocalModel) -> some View {
        let state = model.acquisitionState
        switch state._tag {
        case "NotInstalled":
            Button("Download") { act("SyncLocalModel", model) }.buttonStyle(EdgeButton(height: 36))
                .disabled(model.servingState.assessment?._tag == "DoesNotFit")
        case "InstallFailed":
            Button("Retry") { retry(model) }.buttonStyle(EdgeButton(height: 36))
            Button("Dismiss") { act("AcknowledgeLocalModelSyncFailure", model) }.buttonStyle(EdgeButton(kind: .ghost, height: 36))
        case "Installing":
            transfer(state.progress, "Downloading")
            Button("Cancel") { act("CancelLocalModelSync", model) }.buttonStyle(EdgeButton(height: 36))
        case "Removing":
            Text("Removing…").font(.sans(13)).foregroundStyle(Palette.faint)
        case "Unavailable":
            trash(model)
        default:
            let residency = state.residencyState
            switch residency?._tag {
            case "Ready":
                Text("Running").font(.sans(13)).foregroundStyle(Palette.sageText)
                Button("Stop") { act("StopLocalModel", model) }.buttonStyle(EdgeButton(height: 36))
            case "Loading", "Requested":
                ProgressView(value: residency?.fraction ?? 0).tint(Palette.clay).frame(width: 70)
                Button("Cancel") { act("StopLocalModel", model) }.buttonStyle(EdgeButton(height: 36))
            case "Stopping":
                Text("Stopping…").font(.sans(13)).foregroundStyle(Palette.faint)
            default:
                switch state._tag {
                case "Updating":
                    transfer(state.progress, "Updating")
                    Button("Cancel") { act("CancelLocalModelSync", model) }.buttonStyle(EdgeButton(height: 36))
                case "Optimizing":
                    Text(state.progress.flatMap { p in p.total.flatMap { $0 > 0 ? "Tuning \(p.completed ?? 0)/\($0)" : nil } } ?? "Tuning…")
                        .font(.mono(12)).foregroundStyle(Palette.soft).help("A one-time tuning of this model for your Mac")
                    Button("Load") { act("LoadLocalModel", model) }.buttonStyle(EdgeButton(height: 36))
                case "UpdateAvailable":
                    Button("Update") { act("SyncLocalModel", model) }.buttonStyle(EdgeButton(kind: .ghost, height: 36))
                    Button("Load") { act("LoadLocalModel", model) }.buttonStyle(EdgeButton(height: 36))
                case "UpdateFailed":
                    Button("Dismiss") { act("AcknowledgeLocalModelSyncFailure", model) }.buttonStyle(EdgeButton(kind: .ghost, height: 36))
                    Button("Load") { act("LoadLocalModel", model) }.buttonStyle(EdgeButton(height: 36))
                default:
                    Button("Load") { act("LoadLocalModel", model) }.buttonStyle(EdgeButton(height: 36))
                }
            }
            if state._tag != "External" { trash(model) }
        }
    }

    private func trash(_ model: LocalModel) -> some View {
        Button { store.removing = model } label: { Image(systemName: "trash") }.buttonStyle(EdgeButton(kind: .ghost, height: 34, square: true)).help("Remove")
    }

    @ViewBuilder private func transfer(_ progress: LocalModel.Progress?, _ verb: String) -> some View {
        if let done = progress?.completedBytes, let total = progress?.totalBytes, total > 0 {
            ProgressView(value: done / total).tint(Palette.clay).frame(width: 80)
            Text("\(Int(done / total * 100))%").font(.mono(12))
        } else {
            Text("\(verb)…").font(.sans(13)).foregroundStyle(Palette.faint)
        }
    }

    private func retry(_ model: LocalModel) {
        store.error = nil
        Task {
            do {
                try await Service.shared.call("AcknowledgeLocalModelSyncFailure", ["modelId": model.modelId])
                try await Service.shared.call("SyncLocalModel", ["modelId": model.modelId])
            } catch { store.error = error.localizedDescription }
            await store.refreshModels()
        }
    }
}

struct ConnectionsPage: View {
    @ObservedObject var store: PagesStore
    @ObservedObject var chat: ChatStore
    private let endpoint = "http://127.0.0.1:10100/inference/v1"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageTitle(title: "Connections", subtitle: "Point your coding agents at Edge.") { EmptyView() }
                heading("ENDPOINT", Palette.faint)
                VStack(alignment: .leading, spacing: 10) {
                    Text("OpenAI-compatible API").font(.sans(16, .medium))
                    Text("Served on your computer. Any app or agent can use it, with any API key.").font(.sans(13.5)).foregroundStyle(Palette.soft)
                    HStack {
                        Text(endpoint).font(.mono(14)).textSelection(.enabled)
                        Spacer()
                        Button { copyToPasteboard(endpoint) } label: { Image(systemName: "doc.on.doc") }.buttonStyle(EdgeButton(kind: .ghost, height: 36, square: true))
                    }.padding(.leading, 18).padding(.trailing, 10).frame(height: 52).surface(Palette.inset, radius: 18)
                    Text("Anthropic-compatible apps use /inference/anthropic instead. To use it from another device, turn on network access in Settings.").font(.sans(13)).foregroundStyle(Palette.faint)
                    DisclosureGroup("Example request") {
                        let example = "curl \(endpoint)/chat/completions \\\n  -H \"Content-Type: application/json\" \\\n  -d '{\"model\":\"\(chat.models.first?.id ?? "MODEL_ID")\",\"messages\":[{\"role\":\"user\",\"content\":\"Hello\"}]}'"
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(example).font(.mono(12)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12).surface(Palette.inset, radius: 14)
                            Button("Copy example request") { copyToPasteboard(example) }.buttonStyle(EdgeButton(height: 30))
                        }
                    }.font(.sans(13))
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading).card(30)
                HStack(spacing: 14) {
                    Picker("Model for new connections", selection: $store.connectModel) {
                        Text("Default").tag("")
                        ForEach(chat.models) { Text($0.name).tag($0.id) }
                    }.fixedSize()
                    Toggle("Install the Edge skill", isOn: $store.installSkill).toggleStyle(.checkbox)
                }.font(.sans(13))
                if let notice = store.notice { Text(notice).font(.sans(13)).foregroundStyle(Palette.soft).textSelection(.enabled).padding(16).card(18) }
                if let message = store.connectionsMessage, store.harnesses.isEmpty { Text(message).font(.sans(13.5)).foregroundStyle(Palette.soft) }
                group("INSTALLED ON YOUR MAC", Palette.clay, store.harnesses.filter(\.installed))
                group("NOT INSTALLED", Palette.edge, store.harnesses.filter { !$0.installed })
                if let error = store.error { Label(error, systemImage: "exclamationmark.triangle").font(.sans(13)).foregroundStyle(Palette.clayText) }
            }.padding(EdgeInsets(top: 30, leading: 40, bottom: 30, trailing: 40))
        }
        .task { await store.watchConnections() }
    }

    private func heading(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 10) {
            squircle(5).fill(color).frame(width: 12, height: 12)
            Text(title).font(.mono(11.5)).kerning(1.4).foregroundStyle(Palette.soft)
        }.padding(.top, 14)
    }

    @ViewBuilder private func group(_ title: String, _ color: Color, _ items: [HarnessSnapshot.Harness]) -> some View {
        if !items.isEmpty {
            heading(title, color)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, harness in
                    if index > 0 { Palette.line.frame(height: 1) }
                    HStack(spacing: 18) {
                        Text(String(harness.name.prefix(1))).font(.serif(28)).foregroundStyle(Palette.clayText)
                            .frame(width: 52, height: 52).background(Palette.claySoft, in: squircle(18))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(harness.name).font(.serif(26))
                            let connected = harness.inspection._tag == "Connected"
                            Pill(text: connected ? "Connected" : harness.installed ? "Not connected" : "Not installed",
                                 dot: connected ? Palette.sage : nil, fill: connected ? Palette.sageSoft : Palette.inset, ink: connected ? Palette.sageText : Palette.soft)
                        }
                        Spacer()
                        if let model = store.connectModel.isEmpty ? chat.models.first?.id : store.connectModel {
                            Button("Setup…") { store.describeSetup(harness.id, model: model, origin: "http://127.0.0.1:10100", remote: false) }
                                .buttonStyle(EdgeButton(kind: .ghost))
                                .popover(isPresented: Binding(get: { store.setup?.harness == harness.id }, set: { if !$0 { store.setup = nil } })) {
                                    if let setup = store.setup?.value { SetupView(setup: setup) }
                                }
                        }
                        if harness.installed {
                            if harness.inspection._tag == "Connected" {
                                Button("Disconnect") { store.act("DisconnectHarness", ["harness": harness.id]) {} }.buttonStyle(EdgeButton())
                            } else {
                                Button("Connect") { store.connect(harness.id) }.buttonStyle(EdgeButton(kind: .primary))
                            }
                        }
                    }.padding(.horizontal, 20).padding(.vertical, 16)
                }
            }.card().clipShape(squircle(28))
        }
    }
}

struct SetupView: View {
    let setup: HarnessSetup
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            block("Paste into the agent", setup.prompt)
            block("Or run", setup.runCommand)
            if let url = URL(string: setup.docsUrl), url.scheme == "https" { Link("Documentation", destination: url) }
        }.padding(18).frame(width: 460)
    }
    private func block(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(title).font(.sans(13, .medium)); Spacer(); Button("Copy") { copyToPasteboard(text) }.buttonStyle(EdgeButton(height: 26)) }
            ScrollView { Text(text).font(.mono(11.5)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                .frame(maxHeight: 130).padding(10).surface(Palette.inset, radius: 12)
        }
    }
}

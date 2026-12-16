import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// Small view-local flags. (`@State` needs a macro plugin the Command Line Tools don't ship.)
@MainActor final class Toggles: ObservableObject {
    @Published var reasoning = false
    @Published var details = false
    @Published var settings = false
    @Published var confirm = false
}

private let starters = [
    ("cpu", "Explain how you run on my Mac", "A plain-English tour of what happens on-device", "Explain how you run on my Mac."),
    ("list.bullet", "Summarize an idea in three bullets", "Paste anything and get the short version", "Summarize this in three bullets:\n\n"),
    ("ladybug", "Help me debug a problem", "Describe it, or drop in a file", "Help me debug a problem: "),
]

struct ChatView: View {
    @ObservedObject var store: ChatStore
    @ObservedObject var app: AppModel
    @StateObject private var panel = Toggles()

    private var empty: Bool { store.selected == nil && store.messages.isEmpty }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 16) {
                HStack {
                    if !empty { Text(store.title).font(.serif(30)).lineLimit(1) }
                    Spacer()
                    if !empty {
                        Button { store.export() } label: { Image(systemName: "square.and.arrow.up") }.buttonStyle(EdgeButton(kind: .ghost, square: true)).help("Export as Markdown")
                    }
                    Button { panel.settings.toggle() } label: { Image(systemName: "slider.horizontal.3") }
                        .buttonStyle(EdgeButton(kind: .ghost, square: true)).help("Chat settings")
                        .popover(isPresented: $panel.settings, arrowEdge: .bottom) { ChatSettings(store: store).frame(width: 340, height: 520) }
                    Button { store.newChat() } label: { Label("New chat", systemImage: "square.and.pencil") }.buttonStyle(EdgeButton())
                }
                if empty { greeting } else { transcript }
                VStack(spacing: 14) {
                    if empty { tiles }
                    if let error = store.error {
                        HStack {
                            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.clayText)
                            Spacer()
                            Button("Dismiss") { store.error = nil }.buttonStyle(EdgeButton(kind: .ghost, height: 28))
                        }.font(.sans(13))
                    }
                    if let other = store.models.first(where: { $0.id == store.compareModel }), let current = store.currentModel, other.id != current.id {
                        HStack {
                            Text("Comparing \(current.name) and \(other.name). Edge loads one model at a time, so the second reply starts after the first.")
                            Spacer()
                            Button { store.compareModel = nil } label: { Image(systemName: "xmark") }.buttonStyle(EdgeButton(kind: .ghost, height: 24, square: true))
                        }.font(.sans(12)).foregroundStyle(Palette.soft)
                    }
                    if store.searchingWeb { HStack { ProgressView().controlSize(.small); Text("Searching the web…").font(.sans(13)).foregroundStyle(Palette.soft); Spacer() } }
                    if empty { Starters(store: store) }
                    Composer(store: store, placeholder: empty ? "Message \(store.currentModel?.name ?? "Edge")…" : "Reply to Edge…")
                    Text("Open models can make mistakes. Check anything important.").font(.sans(12)).foregroundStyle(Palette.faint)
                }.frame(maxWidth: 760)
            }
            .padding(EdgeInsets(top: 28, leading: 32, bottom: 18, trailing: 32))
            .frame(maxWidth: .infinity)
            if let html = app.preview { PreviewPanel(html: html) { app.preview = nil } }
        }
        .dropDestination(for: URL.self) { urls, _ in store.drop(urls); return true }
    }

    private var greeting: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        let name = NSFullUserName().split(separator: " ").last.map(String.init) ?? "there"
        return VStack(spacing: 14) {
            Logo(size: 64)
            (Text("\(part), ").font(.serif(58)) + Text("\(name).").font(.serif(58, italic: true)).foregroundColor(Palette.clay))
                .multilineTextAlignment(.center)
            Text("Everything here runs on this Mac. Nothing leaves it.").font(.sans(16)).foregroundStyle(Palette.soft)
        }.frame(maxHeight: .infinity)
    }

    private var tiles: some View {
        HStack(spacing: 14) {
            ForEach(starters, id: \.1) { icon, title, detail, prompt in
                Button { store.draft = prompt } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: icon).foregroundStyle(Palette.clayText).frame(width: 38, height: 38).background(Palette.claySoft, in: squircle(13))
                        Text(title).font(.sans(14.5, .medium)).foregroundStyle(Palette.text)
                        Text(detail).font(.sans(13)).foregroundStyle(Palette.soft)
                    }
                    .multilineTextAlignment(.leading).padding(18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).card(24)
                }.buttonStyle(.plain)
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(store.transcript) { message in MessageView(store: store, message: message, latest: message.id == store.messages.last?.id).id(message.id) }
                    Color.clear.frame(height: 1).id("end")
                }
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: store.transcript.last?.content?.last?.text) { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: store.messages.count) { proxy.scrollTo("end", anchor: .bottom) }
        }
    }
}

struct Composer: View {
    @ObservedObject var store: ChatStore
    let placeholder: String
    @ObservedObject private var pages = AppModel.shared.pages
    @StateObject private var panel = Toggles()
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !store.uploads.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(store.uploads) { upload in
                            Button { store.uploads.removeAll { $0.id == upload.id } } label: { Label(upload.name, systemImage: "xmark") }
                                .buttonStyle(EdgeButton(height: 30))
                        }
                    }
                }
            }
            TextField("", text: $store.draft, prompt: Text(placeholder).foregroundColor(Palette.faint), axis: .vertical)
                .textFieldStyle(.plain).font(.sans(16)).lineLimit(1...12).focused($focused)
                .onAppear { focused = true }
                // Return sends; Shift-Return and Option-Return stay newlines.
                .onKeyPress(keys: [.return], phases: .down) { press in
                    if press.modifiers.contains(.shift) || press.modifiers.contains(.option) { return .ignored }
                    store.send(); return .handled
                }
                .onKeyPress(keys: ["v"], phases: .down) { press in
                    press.modifiers.contains(.command) && store.pasteImage() ? .handled : .ignored
                }
            HStack(spacing: 10) {
                Button { store.attach() } label: { Image(systemName: "paperclip") }
                    .buttonStyle(EdgeButton(kind: .ghost, height: 38, square: true)).help("Attach files")
                Button {
                    if TavilyKey.value == nil { AppModel.shared.pages.settingsTab = "Chat"; AppModel.shared.openSettings() }
                    else { store.webSearch.toggle() }
                } label: {
                    HStack(spacing: 6) { Image(systemName: "globe"); if store.webSearch { Text("Search").font(.sans(13, .medium)).fixedSize() } }
                        .foregroundStyle(store.webSearch ? Palette.clayText : Palette.soft)
                }
                .buttonStyle(EdgeButton(kind: .ghost, height: 38)).help("Search the web with Tavily for this message")
                if let reply = store.checkable {
                    Button { store.checkFacts(reply) } label: {
                        if store.checking.contains(reply.id) { ProgressView().controlSize(.small) } else { Image(systemName: "checkmark.seal") }
                    }
                    .buttonStyle(EdgeButton(kind: .ghost, height: 38, square: true)).disabled(store.checking.contains(reply.id))
                    .help("Fact check the last reply on the web (sends it to Exa)")
                }
                Button { store.chooseFolder() } label: {
                    HStack(spacing: 6) { Image(systemName: "folder"); if let folder = store.folder { Text((folder as NSString).lastPathComponent).font(.sans(13)) } }
                }
                .buttonStyle(EdgeButton(kind: .ghost, height: 38)).help("Search a folder when answering")
                if store.folder != nil {
                    Button { store.folderChoice = "" } label: { Image(systemName: "xmark") }.buttonStyle(EdgeButton(kind: .ghost, height: 28, square: true)).help("Stop searching the folder")
                }
                Spacer()
                if let used = store.contextUsed {
                    Button { panel.details.toggle() } label: { HStack(spacing: 6) {
                        Circle().trim(from: 0, to: used).stroke(Palette.clay, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                            .background(Circle().stroke(Palette.line, lineWidth: 3)).frame(width: 14, height: 14)
                        Text("\(Int(used * 100))%").font(.mono(11.5)).foregroundStyle(Palette.faint).fixedSize()
                    }.frame(height: 38).padding(.horizontal, 6).contentShape(Rectangle()) }.buttonStyle(.plain).help("Context used by the last reply")
                    .popover(isPresented: $panel.details) { ContextBreakdown(store: store) }
                }
                chip(filled: true) {
                    ForEach(store.models) { model in Button(model.name) { store.choose(model: model.id) } }
                } label: {
                    Circle().fill(Palette.sage).frame(width: 8, height: 8)
                    Text(store.currentModel?.name ?? "Choose a model")
                }
                if store.models.count > 1 {
                    chip(filled: false) {
                        Button("Off") { store.compareModel = nil }
                        ForEach(store.models.filter { $0.id != store.model }) { model in Button(model.name) { store.compareModel = model.id } }
                    } label: {
                        Image(systemName: "rectangle.split.2x1")
                                    }
                }
                if store.loaded {
                    Button { AppModel.shared.pages.act("StopActiveLocalModel", [:]) { await AppModel.shared.pages.refreshModels() } } label: { Image(systemName: "eject") }
                        .buttonStyle(EdgeButton(kind: .ghost, height: 38, square: true)).help("Unload the model and free its memory")
                }
                if let efforts = store.currentModel?.reasoning?.supported_efforts, !efforts.isEmpty {
                    chip(filled: false) {
                        ForEach(efforts, id: \.self) { effort in Button(effort.capitalized) { store.effort = effort } }
                    } label: {
                        Image(systemName: "sparkle")
                        Text((store.effort ?? "none").capitalized)
                    }
                }
                Button { store.running ? store.stop() : store.send() } label: {
                    Image(systemName: store.running ? "stop.fill" : "arrow.up").font(.system(size: 16, weight: .semibold))
                }
                .buttonStyle(EdgeButton(kind: .primary, height: 42, square: true))
                .help(store.running ? "Stop" : "Send")
            }
        }
        .padding(EdgeInsets(top: 18, leading: 22, bottom: 14, trailing: 18))
        .surface(Palette.card, radius: 28, border: Palette.edge)
        .shadow(color: .black.opacity(0.07), radius: 14, y: 8)
    }

    private func chip<Items: View, Content: View>(filled: Bool, @ViewBuilder items: () -> Items, @ViewBuilder label: () -> Content) -> some View {
        Menu { items() } label: {
            HStack(spacing: 8) {
                label()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.sans(13.5)).foregroundStyle(filled ? Palette.text : Palette.soft)
            .padding(.horizontal, 12).frame(height: 38)
            .surface(filled ? Palette.inset : .clear, radius: 13)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}

struct MessageView: View {
    @ObservedObject var store: ChatStore
    let message: Message
    let latest: Bool
    @StateObject private var open = Toggles()

    var body: some View {
        if message.type == "user" {
            VStack(alignment: .trailing, spacing: 6) {
                ForEach(Array((message.attachments ?? []).enumerated()), id: \.offset) { _, file in
                    if file.type == "image", let chat = store.selected, let id = file.storedId { Thumbnail(chatId: chat, attachmentId: id) }
                    else if file.label == WebSearch.fileName, let chat = store.selected, let id = file.storedId { WebSources(chatId: chat, attachmentId: id) }
                    else { Pill(text: file.label, icon: "doc") }
                }
                if let text = message.text, !text.isEmpty {
                    Text(text).font(.chat(15)).lineSpacing(4).textSelection(.enabled)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .surface(Palette.inset, radius: 22)
                        .frame(maxWidth: 520, alignment: .trailing)
                        .contextMenu { Button("Copy message") { copyToPasteboard(text) } }
                }
                if let sources = message.sources { SourceList(sources: sources) }
            }.frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if let previous = message.previous, latest, message.end != nil {
                    HStack(alignment: .top, spacing: 14) {
                        reply(previous.content, keeping: previous.id)
                        reply(message.content ?? [], keeping: message.id)
                    }
                } else {
                    parts(message.content ?? [])
                }
                status
                if let report = store.factReports[message.id] { FactCheck(report: report) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func reply(_ content: [ContentPart], keeping id: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            parts(content)
            Button("Keep this reply") { store.keep(id) }.buttonStyle(EdgeButton(height: 34))
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).card(22)
    }

    private func parts(_ content: [ContentPart]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(content.enumerated()), id: \.offset) { _, part in
                if part.type == "reasoning" {
                    VStack(alignment: .leading, spacing: 8) {
                        Button { open.reasoning.toggle() } label: {
                            Pill(text: thought(part), icon: open.reasoning ? "chevron.down" : "chevron.right")
                        }.buttonStyle(.plain)
                        if open.reasoning {
                            Text(part.text).font(.sans(13.5)).lineSpacing(4).foregroundStyle(Palette.soft).textSelection(.enabled)
                                .padding(.leading, 12).overlay(alignment: .leading) { Rectangle().fill(Palette.line).frame(width: 2) }
                        }
                    }
                } else {
                    Markdown(source: part.text, sources: store.sources(for: message))
                }
            }
        }
    }

    private func thought(_ part: ContentPart) -> String {
        guard message.end != nil, let time = part.time else { return "Thinking" }
        return String(format: "Thought for %.1f s", (time.ended - time.started) / 1000)
    }

    @ViewBuilder private var status: some View {
        if let end = message.end {
            if let problem = problem(end.outcome) {
                Label(problem, systemImage: "exclamationmark.circle").font(.sans(13.5)).foregroundStyle(Palette.clayText)
            }
            HStack(spacing: 10) {
                if let usage = end.usage, let timings = end.timings, timings.predictedMs > 0, usage.completionTokens > 1 {
                    let speed = Double(usage.completionTokens - 1) * 1000 / timings.predictedMs
                    Pill(text: "About \(Int((speed * 0.75).rounded())) words a second", icon: "bolt")
                    Button { open.details.toggle() } label: { Text("Details") }
                        .buttonStyle(EdgeButton(kind: .ghost, height: 26))
                        .popover(isPresented: $open.details) {
                            Grid(alignment: .leading, verticalSpacing: 6) {
                                GridRow { Text("Model"); Text(store.models.first { $0.id == message.model }?.name ?? message.model ?? "") }
                                GridRow { Text("Decode"); Text(String(format: "%.1f tok/s", speed)) }
                                GridRow { Text("Prefill"); Text(timings.promptMs > 0 ? String(format: "%.1f tok/s", Double(usage.promptTokens - usage.cachedTokens) * 1000 / timings.promptMs) : "–") }
                                GridRow { Text("First token"); Text(String(format: "%.0f ms", timings.timeToFirstTokenMs)) }
                                GridRow { Text("Tokens"); Text("\(usage.promptTokens) in · \(usage.completionTokens) out") }
                            }.font(.mono(12)).padding(16)
                        }
                }
                Spacer()
                Button { copyToPasteboard((message.content ?? []).filter { $0.type == "text" }.map(\.text).joined()) } label: { Image(systemName: "doc.on.doc") }.help("Copy reply")
                    .buttonStyle(EdgeButton(kind: .ghost, height: 34, square: true))
                if latest {
                    Button { store.retry() } label: { Image(systemName: "arrow.clockwise") }.help("Try again")
                        .buttonStyle(EdgeButton(kind: .ghost, height: 34, square: true))
                }
            }
        } else {
            HStack(spacing: 10) { ProgressView().controlSize(.small); Text(store.live?.status ?? "Working").font(.sans(13.5)).foregroundStyle(Palette.soft) }
        }
    }

    private func problem(_ outcome: ResponseOutcome) -> String? {
        switch outcome.type {
        case "failed": return outcome.error?.message ?? outcome.error?.code ?? "The response failed."
        case "stopped": return outcome.by == "user" ? "Stopped" : "The response ended before completion. Retry to continue."
        default: return outcome.finishReason == "length" ? "Output limit reached" : nil
        }
    }
}

struct ChatSettings: View {
    @ObservedObject var store: ChatStore

    private func number(_ title: String, _ path: WritableKeyPath<ResponseSettings, Double?>) -> some View {
        TextField(title, value: Binding(get: { store.settings[keyPath: path] }, set: { store.settings[keyPath: path] = $0 }), format: .number, prompt: Text("Default"))
    }
    private func integer(_ title: String, _ path: WritableKeyPath<ResponseSettings, Int?>) -> some View {
        TextField(title, value: Binding(get: { store.settings[keyPath: path] }, set: { store.settings[keyPath: path] = $0 }), format: .number.grouping(.never), prompt: Text("Default"))
    }

    var body: some View {
        Form {
            Section("System prompt") {
                TextEditor(text: $store.settings.systemPrompt).font(.sans(13)).frame(minHeight: 140)
            }
            Section("Sampling") {
                number("Temperature", \.temperature)
                integer("Max output tokens", \.maxOutputTokens)
                number("Top P", \.topP)
                integer("Top K", \.topK)
                number("Min P", \.minP)
                number("Repetition penalty", \.repetitionPenalty)
                number("Presence penalty", \.presencePenalty)
                number("Frequency penalty", \.frequencyPenalty)
                integer("Seed", \.seed)
                TextField("Stop sequences", text: Binding(
                    get: { store.settings.stop.joined(separator: ",") },
                    set: { store.settings.stop = $0.isEmpty ? [] : $0.components(separatedBy: ",") }), prompt: Text("comma separated"))
            }
            Button("Save as this model's default") { store.saveDefaults() }
            Button("Reset to standard") { store.clearDefaults() }
        }.formStyle(.grouped)
    }
}

/// An HTML reply beside the chat: rendered with all network loads blocked, or as code.
struct PreviewPanel: View {
    let html: String
    let close: () -> Void
    @StateObject private var mode = PreviewMode()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("HTML").font(.mono(11.5)).kerning(1.4).foregroundStyle(Palette.faint)
                Spacer()
                Segmented(options: ["Preview", "Code"], choice: $mode.tab)
                Button { copyToPasteboard(html) } label: { Image(systemName: "doc.on.doc") }.buttonStyle(EdgeButton(kind: .ghost, height: 36, square: true))
                Button(action: close) { Image(systemName: "xmark") }.buttonStyle(EdgeButton(kind: .ghost, height: 36, square: true))
            }.padding(EdgeInsets(top: 14, leading: 20, bottom: 12, trailing: 14))
            Palette.line.frame(height: 1)
            if mode.tab == "Preview" { Sandbox(html: html).clipShape(squircle(20)).padding(18) }
            else { ScrollView { CodeLines(language: "html", code: html) }.frame(maxHeight: .infinity) }
            Label("Runs in a sandbox with no network access.", systemImage: "lock.shield")
                .font(.sans(12)).foregroundStyle(Palette.faint).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.bottom, 16)
        }
        .frame(width: 390).surface(Palette.card, radius: 28).clipShape(squircle(28))
        .padding(.vertical, 20).padding(.trailing, 20)
    }
}

@MainActor final class PreviewMode: ObservableObject { @Published var tab = "Preview" }

struct Sandbox: NSViewRepresentable {
    let html: String

    /// Every address with a network or disk scheme. The page itself is loaded as a string, so it is not one.
    private static let rules = "[" + ["^https?:", "^wss?:", "^ftp:", "^file:"]
        .map { "{\"trigger\":{\"url-filter\":\"\($0)\"},\"action\":{\"type\":\"block\"}}" }
        .joined(separator: ",") + "]"

    final class Loaded { var html: String? }
    func makeCoordinator() -> Loaded { Loaded() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // Content rules don't cover peer connections, so scripts don't get them at all.
        configuration.userContentController.addUserScript(WKUserScript(
            source: "delete window.RTCPeerConnection; delete window.webkitRTCPeerConnection;",
            injectionTime: .atDocumentStart, forMainFrameOnly: false))
        return WKWebView(frame: .zero, configuration: configuration)
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        guard context.coordinator.html != html else { return }
        context.coordinator.html = html
        // Nothing loads until the blocking rules are installed; if they fail nothing loads.
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "offline", encodedContentRuleList: Self.rules) { rules, _ in
            guard let rules else { return }
            view.configuration.userContentController.add(rules)
            view.loadHTMLString(html, baseURL: nil)
        }
    }
}

struct Thumbnail: View {
    let chatId: String
    let attachmentId: String
    @StateObject private var loaded = LoadedImage()

    var body: some View {
        Group {
            if let image = loaded.image { Image(nsImage: image).resizable().scaledToFit() }
            else { Pill(text: "Image", icon: "photo") }
        }
        .frame(maxWidth: 220, maxHeight: 180, alignment: .trailing).clipShape(squircle(14))
        .task {
            let content: AttachmentContent? = try? await Service.shared.query("ReadChatAttachment", ["chatId": chatId, "attachmentId": attachmentId])
            loaded.image = content?.data.flatMap { Data(base64Encoded: $0) }.flatMap(NSImage.init(data:))
        }
    }
}
@MainActor final class LoadedImage: ObservableObject { @Published var image: NSImage? }

struct SourceList: View {
    let sources: MessageSources
    @StateObject private var open = Toggles()

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Button { open.details.toggle() } label: {
                Pill(text: "\(sources.passages.count) passage\(sources.passages.count == 1 ? "" : "s") from \((sources.folder as NSString).lastPathComponent) · \(sources.files) file\(sources.files == 1 ? "" : "s") searched" + (sources.skippedCount > 0 ? " · \(sources.skippedCount) skipped" : ""), icon: "folder")
            }.buttonStyle(.plain)
            if open.details {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(sources.passages) { passage in
                        VStack(alignment: .leading, spacing: 3) {
                            Button("[\(passage.number)] \(passage.path) \(place(passage.locator))") {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: sources.folder).appendingPathComponent(passage.path)])
                            }.buttonStyle(.plain).font(.mono(12)).foregroundStyle(Palette.clayText)
                            Text(passage.text).font(.sans(12.5)).foregroundStyle(Palette.soft).lineLimit(6).textSelection(.enabled)
                        }
                    }
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).surface(Palette.inset, radius: 18)
            }
        }
    }

    private func place(_ locator: MessageSources.Locator) -> String {
        if let page = locator.page { return "page \(page)" }
        return "lines \(locator.start ?? 0)–\(locator.end ?? 0)"
    }
}

struct FactCheck: View {
    let report: FactReport
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FACT CHECK").font(.mono(11)).kerning(1.3).foregroundStyle(Palette.faint)
            if report.claims.isEmpty { Text("No checkable claims found.").font(.sans(13)) }
            ForEach(Array(report.claims.enumerated()), id: \.offset) { _, claim in
                VStack(alignment: .leading, spacing: 4) {
                    Pill(text: claim.verdict.capitalized,
                         fill: claim.verdict == "correct" ? Palette.sageSoft : claim.verdict == "wrong" ? Palette.claySoft : Palette.inset,
                         ink: claim.verdict == "correct" ? Palette.sageText : claim.verdict == "wrong" ? Palette.clayText : Palette.soft)
                    Text(claim.claim).font(.sans(13.5, .medium))
                    Text(claim.explanation).font(.sans(12.5)).foregroundStyle(Palette.soft)
                    if let source = claim.source, let url = URL(string: source.url), url.scheme == "https" || url.scheme == "http" {
                        Link(source.title, destination: url).font(.sans(12.5))
                    }
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).card(22)
    }
}

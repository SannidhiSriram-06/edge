import SwiftUI

/// How the search is ordered and narrowed, each choice one of Hugging Face's own.
struct SearchOptions: Equatable {
    enum Sort: String, CaseIterable {
        case trending, downloads, likes, updated, created
        var label: String {
            switch self {
            case .trending: "Trending"
            case .downloads: "Most downloads"
            case .likes: "Most likes"
            case .updated: "Recently updated"
            case .created: "Recently created"
            }
        }
    }
    enum ModelTask: String, CaseIterable {
        case any, text_generation, image_text_to_text
        var label: String {
            switch self {
            case .any: "Any task"
            case .text_generation: "Text generation"
            case .image_text_to_text: "Vision"
            }
        }
    }
    /// Parameter count, in billions.
    enum Size: CaseIterable {
        case any, small, medium, large, huge
        var label: String {
            switch self {
            case .any: "Any size"
            case .small: "Under 4B"
            case .medium: "4B to 10B"
            case .large: "10B to 35B"
            case .huge: "Over 35B"
            }
        }
        var billions: (min: Int?, max: Int?) {
            switch self {
            case .any: (nil, nil)
            case .small: (nil, 4)
            case .medium: (4, 10)
            case .large: (10, 35)
            case .huge: (35, nil)
            }
        }
    }
    static let licenses = [("", "Any license"), ("apache-2.0", "Apache 2.0"), ("mit", "MIT"), ("llama3.1", "Llama 3.1"),
                           ("llama3.2", "Llama 3.2"), ("llama3.3", "Llama 3.3"), ("gemma", "Gemma")]

    var sort = Sort.trending
    var task = ModelTask.any
    var size = Size.any
    var license = ""

    var payload: [String: Any] {
        var fields: [String: Any] = ["sort": sort.rawValue]
        if task != .any { fields["task"] = task.rawValue }
        if !license.isEmpty { fields["license"] = license }
        if let min = size.billions.min { fields["minParameters"] = min * 1_000_000_000 }
        if let max = size.billions.max { fields["maxParameters"] = max * 1_000_000_000 }
        return fields
    }
}

/// Finding any GGUF model on Hugging Face, picking a version and context, and downloading it.
@MainActor final class ExploreStore: ObservableObject {
    @Published var query = ""
    @Published var options = SearchOptions()
    @Published var results: [SearchResults.Result] = []
    @Published var cursor: String?
    @Published var searching = false
    @Published var inspecting: String?
    @Published var inspection: Inspection?
    @Published var rungs: [ContextRungs.Rung] = []
    @Published var version: String?
    @Published var context = 0  // 0 is automatic.
    @Published var message: String?
    private var search: Task<Void, Never>?

    /// A changed sort or filter searches, unless nothing is asked for any more: then the page is as it opened.
    func narrow() {
        if query.trimmingCharacters(in: .whitespaces).isEmpty && options == SearchOptions() {
            search?.cancel()
            searching = false; results = []; cursor = nil; inspection = nil; message = nil
        } else { find() }
    }

    func find(more: Bool = false) {
        let text = query.trimmingCharacters(in: .whitespaces)
        // A link or `owner/repo` names one repository: inspect it instead of searching.
        if text.hasPrefix("http") || text.hasPrefix("/") || text.contains("/") { inspect(text); return }
        search?.cancel()
        searching = true; message = nil
        if !more { inspection = nil; results = []; cursor = nil }
        var payload = options.payload.merging(["query": text, "limit": 20]) { $1 }
        if more, let cursor { payload["cursor"] = cursor }
        search = Task {
            do {
                let page: SearchResults = try await Service.shared.query("SearchHuggingFaceModels", payload)
                if Task.isCancelled { return }
                results = more ? results + page.results : page.results
                cursor = page.nextCursor
                if results.isEmpty { message = "No GGUF models match." }
            } catch {
                if Task.isCancelled { return }
                message = error.localizedDescription
            }
            searching = false
        }
    }

    func inspect(_ reference: String) {
        inspecting = reference; inspection = nil; message = nil; rungs = []; context = 0
        Task {
            do {
                let found: Inspection = try await Service.shared.query("InspectModelCandidate", ["reference": reference], timeout: 180)
                guard inspecting == reference else { return }
                inspection = found
                choose(found.versions.first(where: \.recommended)?.label ?? found.versions.first?.label)
                if found.versions.isEmpty { message = "This repository has no version Edge can run." }
            } catch { message = error.localizedDescription }
            if inspecting == reference { inspecting = nil }
        }
    }

    func choose(_ label: String?) {
        version = label; context = 0; rungs = []
        guard let inspection, let chosen = inspection.versions.first(where: { $0.label == label }),
              let repository = inspection.source.repository, let commit = inspection.source.commit else { return }
        let target: [String: Any] = ["_tag": "Candidate", "source": ["_tag": "HuggingFace", "repository": repository, "commit": commit], "files": chosen.files]
        Task {
            let list: ContextRungs? = try? await Service.shared.query("ListContextRungs", ["target": target], timeout: 120)
            if version == label { rungs = list?.rungs ?? [] }
        }
    }

    func download(force: Bool = false, done: @escaping () -> Void) {
        guard let inspection, let repository = inspection.source.repository, let version else { return }
        var payload: [String: Any] = ["repository": repository, "version": version, "drafter": ["_tag": "Auto"], "force": force]
        if let commit = inspection.source.commit { payload["revision"] = commit }
        if context > 0 { payload["context"] = ["_tag": "Fixed", "tokens": context] }
        message = "Starting…"
        Task {
            do {
                try await Service.shared.call("AddHuggingFaceModel", payload, timeout: 180)
                self.inspection = nil; message = nil
                done()
            } catch { message = error.localizedDescription }
        }
    }
}

func contextLabel(_ tokens: Int) -> String { tokens >= 1024 ? "\(tokens / 1024)K" : "\(tokens)" }

struct HuggingFaceSearch: View {
    @ObservedObject var pages: PagesStore
    @StateObject private var store = ExploreStore()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("", text: $store.query, prompt: Text("Search Hugging Face, or paste a link or owner/repo"))
                    .textFieldStyle(.plain).font(.sans(14)).padding(.horizontal, 14).frame(height: 40).surface(Palette.card, radius: 14)
                    .onSubmit { store.find() }
                Button("Search") { store.find() }.buttonStyle(EdgeButton(kind: .primary))
                if store.searching || store.inspecting != nil { ProgressView().controlSize(.small) }
            }
            HStack(spacing: 10) {
                Picker("Sort", selection: $store.options.sort) {
                    ForEach(SearchOptions.Sort.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Task", selection: $store.options.task) {
                    ForEach(SearchOptions.ModelTask.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Size", selection: $store.options.size) {
                    ForEach(SearchOptions.Size.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("License", selection: $store.options.license) {
                    ForEach(SearchOptions.licenses, id: \.0) { Text($0.1).tag($0.0) }
                }
                if store.options != SearchOptions() { Button("Reset") { store.options = SearchOptions() }.buttonStyle(EdgeButton(kind: .ghost, height: 28)) }
            }
            .pickerStyle(.menu).labelsHidden().fixedSize().font(.sans(12.5))
            .onChange(of: store.options) { _, _ in store.narrow() }
            Color.clear.frame(height: 0).task(id: pages.exploreQuery) {
                if !pages.exploreQuery.isEmpty { store.query = pages.exploreQuery; pages.exploreQuery = ""; store.find() }
            }
            if let message = store.message { Text(message).font(.sans(13)).foregroundStyle(Palette.clayText) }
            if let reference = store.inspecting { Text("Reading \(reference)… this can take a minute.").font(.sans(13)).foregroundStyle(Palette.soft) }
            if let inspection = store.inspection { detail(inspection) }
            if !store.results.isEmpty && store.inspection == nil {
                VStack(spacing: 0) {
                    ForEach(store.results) { result in
                        Button { store.inspect(result.repository) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.displayName).font(.sans(15, .medium))
                                    Text("\(result.uploader) · \(result.downloads.formatted(.number.notation(.compactName))) downloads").font(.mono(12)).foregroundStyle(Palette.faint)
                                }
                                Spacer()
                                if result.gated { Pill(text: "Gated", icon: "lock") }
                                Image(systemName: "chevron.right").foregroundStyle(Palette.faint)
                            }.padding(.horizontal, 18).padding(.vertical, 11).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Palette.line.frame(height: 1)
                    }
                    if store.cursor != nil { Button("Show more") { store.find(more: true) }.buttonStyle(EdgeButton(kind: .ghost)).padding(8) }
                }.card().clipShape(squircle(28))
            }
        }
    }

    private func detail(_ inspection: Inspection) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading) {
                    Text(inspection.displayName).font(.serif(32))
                    Text([inspection.source.repository, inspection.license].compactMap { $0 }.joined(separator: " · ")).font(.mono(12)).foregroundStyle(Palette.faint)
                }
                Spacer()
                Button { store.inspection = nil } label: { Image(systemName: "xmark") }.buttonStyle(EdgeButton(kind: .ghost, height: 34, square: true))
            }
            if inspection.unsupportedArchitecture != nil {
                Text("Edge can't run this model's architecture yet.").font(.sans(13.5)).foregroundStyle(Palette.clayText)
            }
            ForEach(inspection.versions) { version in
                Button { store.choose(version.label) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: store.version == version.label ? "largecircle.fill.circle" : "circle").foregroundStyle(Palette.clay)
                        Text(version.label).font(.mono(13)).frame(width: 130, alignment: .leading)
                        Text(formatBytes(version.downloadBytes)).font(.mono(12.5)).foregroundStyle(Palette.soft).frame(width: 90, alignment: .leading)
                        if let assessment = version.assessment {
                            FitPill(fit: inspection.unsupportedArchitecture == nil ? Fit(assessment, unifiedBytes: pages.hardware?.unifiedGpuCapacityBytes) : .unsupported)
                            if let why = assessment.refusal { Text(why).font(.sans(12.5)).foregroundStyle(Palette.faint) }
                            if let speed = assessment.wordsPerSecond { Text("~\(speed) words/s").font(.sans(12.5)).foregroundStyle(Palette.faint) }
                        }
                        if version.recommended { Pill(text: "Recommended", icon: "star") }
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            HStack {
                Picker("Context", selection: $store.context) {
                    Text("Automatic").tag(0)
                    ForEach(store.rungs) { rung in Text("\(contextLabel(rung.tokens)) · \(formatBytes(rung.memoryBytes))\(rung.fits ? "" : " (too big)")").tag(rung.tokens) }
                }.fixedSize()
                Spacer()
                let chosen = inspection.versions.first { $0.label == store.version }?.assessment
                let tooBig = chosen?._tag == "DoesNotFit"
                Button(tooBig ? "Download anyway" : "Download") {
                    store.download(force: tooBig) { pages.tab = "Your models"; Task { await pages.refreshModels() } }
                }.buttonStyle(EdgeButton(kind: .primary, height: 44)).disabled(store.version == nil || inspection.unsupportedArchitecture != nil || chosen?._tag == "Unsupported")
            }
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading).card(30)
    }
}

/// What an installed model takes in memory, how fast it should run, and its context window.
struct ModelDetail: View {
    @ObservedObject var pages: PagesStore
    let model: LocalModel
    @StateObject private var store = RungStore()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let assessment = model.servingState.assessment
        return VStack(alignment: .leading, spacing: 10) {
            Text(model.presentation.displayName).font(.serif(26))
            if let text = model.presentation.description { Text(text).font(.sans(12.5)).foregroundStyle(Palette.soft).fixedSize(horizontal: false, vertical: true) }
            if let failure = model.acquisitionState.residencyState?.failure?.message {
                Text(failure).font(.sans(13)).foregroundStyle(Palette.clayText).fixedSize(horizontal: false, vertical: true)
            }
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 5) {
                if let breakdown = assessment?.memory?.breakdown {
                    GridRow { Text("Weights"); Text(formatBytes(breakdown.weightsBytes)) }
                    GridRow { Text("Context"); Text(formatBytes(breakdown.contextBytes)) }
                    GridRow { Text("Overhead"); Text(formatBytes(breakdown.overheadBytes)) }
                }
                if let context = assessment?.served?.contextLength { GridRow { Text("Window"); Text("\(contextLabel(context)) tokens") } }
                if let speed = assessment?.wordsPerSecond { GridRow { Text("Speed"); Text("about \(speed) words/s") } }
            }.font(.mono(12))
            if !store.rungs.isEmpty {
                Picker("Context window", selection: Binding(get: { store.chosen }, set: { tokens in
                    store.chosen = tokens
                    let choice: [String: Any] = tokens == 0 ? ["_tag": "Auto"] : ["_tag": "Fixed", "tokens": tokens]
                    pages.act("SetModelContext", ["modelId": model.modelId, "context": choice]) { await pages.refreshModels() }
                })) {
                    Text("Automatic").tag(0)
                    ForEach(store.rungs.filter(\.fits)) { rung in Text("\(contextLabel(rung.tokens)) · \(formatBytes(rung.memoryBytes))").tag(rung.tokens) }
                }
            }
            Button { pages.detail = nil; openWindow(id: "versions", value: model.modelId) } label: { Label("All versions on this Mac", systemImage: "square.stack") }
                .buttonStyle(EdgeButton(height: 30))
            if model.modelId.hasPrefix("hf:") {
                Button("Explore other versions") {
                    pages.exploreQuery = model.modelId.dropFirst(3).split(separator: "/").prefix(2).joined(separator: "/")
                    pages.detail = nil; pages.tab = "Explore"
                }.buttonStyle(EdgeButton(height: 30))
            }
            if let path = model.acquisitionState.installation?.primaryPath {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }.buttonStyle(EdgeButton(height: 30))
            }
        }
        .padding(18).frame(width: 340, alignment: .leading)
        .task {
            let list: ContextRungs? = try? await Service.shared.query("ListContextRungs", ["target": ["_tag": "Model", "modelId": model.modelId]], timeout: 120)
            store.rungs = list?.rungs ?? []
        }
    }
}

@MainActor final class RungStore: ObservableObject {
    @Published var rungs: [ContextRungs.Rung] = []
    @Published var chosen = 0
}

import SwiftUI

/// One version of a model and the engine's verdict on it for this Mac.
struct Version: Identifiable {
    enum Source {
        case catalog(LocalModel)
        case repository(repository: String, commit: String, files: [String], label: String)
    }
    let id: String
    let name: String
    let origin: String
    let downloadBytes: Double
    let assessment: Assessment?
    let supported: Bool
    let source: Source

    /// The arguments `ListContextRungs` takes for this version.
    var target: [String: Any] {
        switch source {
        case .catalog(let model): ["_tag": "Model", "modelId": model.modelId]
        case .repository(let repository, let commit, let files, _):
            ["_tag": "Candidate", "source": ["_tag": "HuggingFace", "repository": repository, "commit": commit], "files": files]
        }
    }
}

/// `owner/repo` of a Hugging Face model id.
private func repository(of modelId: String) -> String? {
    guard modelId.hasPrefix("hf:") else { return nil }
    let parts = modelId.dropFirst(3).split(separator: "/")
    return parts.count > 2 ? parts.prefix(2).joined(separator: "/") : nil
}

@MainActor final class VersionsStore: ObservableObject {
    @Published var title = "Model versions"
    @Published var versions: [Version] = []
    @Published var repositories: [String] = []
    @Published var scanned: Set<String> = []
    @Published var scanning: String?
    @Published var expanded: String?
    @Published var rungs: [ContextRungs.Rung]?
    @Published var error: String?

    /// The catalog's versions of the model, which are already assessed.
    func load(_ modelId: String) async {
        do {
            let catalog: Catalog = try await Service.shared.query("GetModelCatalog")
            let all = catalog.models?.map(\.product) ?? []
            guard let chosen = all.first(where: { $0.modelId == modelId }) else { throw ServiceError(message: "This model is no longer listed.") }
            title = chosen.presentation.displayName
            let family = all.filter { $0.presentation.displayName == title }
            versions = family.map { model in
                Version(id: model.modelId, name: model.presentation.variantLabel ?? (model.modelId as NSString).lastPathComponent,
                        origin: repository(of: model.modelId) ?? "On this Mac",
                        downloadBytes: model.storageBytes > 0 ? model.storageBytes : model.acquisitionState.progress?.totalBytes ?? 0,
                        assessment: model.servingState.assessment, supported: true, source: .catalog(model))
            } + versions.filter { if case .repository = $0.source { true } else { false } }
            repositories = Array(Set(family.compactMap { repository(of: $0.modelId) })).sorted()
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    /// Every other quant in the model's repositories, assessed by the service one repository at a time.
    func scanRepositories() async {
        for name in repositories where !scanned.contains(name) {
            scanning = name
            do {
                let found: Inspection = try await Service.shared.query("InspectModelCandidate", ["reference": name], timeout: 240)
                guard let commit = found.source.commit else { continue }
                let listed = Set(versions.map(\.id))
                versions += found.versions.compactMap { version -> Version? in
                    let id = "hf:\(name)/\(version.files.first ?? version.label)"
                    guard !listed.contains(id) else { return nil }
                    return Version(id: id, name: version.label, origin: name, downloadBytes: version.downloadBytes, assessment: version.assessment,
                                   supported: found.unsupportedArchitecture == nil,
                                   source: .repository(repository: name, commit: commit, files: version.files, label: version.label))
                }
                scanned.insert(name)
            } catch { if !Task.isCancelled { self.error = "\(name): \(error.localizedDescription)" } }
        }
        scanning = nil
    }

    func toggle(_ version: Version) {
        if expanded == version.id { expanded = nil; return }
        expanded = version.id
        rungs = nil
        Task {
            do {
                let list: ContextRungs = try await Service.shared.query("ListContextRungs", ["target": version.target], timeout: 180)
                if expanded == version.id { rungs = list.rungs }
            } catch { if expanded == version.id { rungs = []; self.error = error.localizedDescription } }
        }
    }

    func download(_ version: Version, then: @escaping () async -> Void) {
        Task {
            do {
                switch version.source {
                case .catalog(let model): try await Service.shared.call("SyncLocalModel", ["modelId": model.modelId])
                case .repository(let repository, let commit, _, let label):
                    try await Service.shared.call("AddHuggingFaceModel", ["repository": repository, "revision": commit, "version": label,
                                                                          "drafter": ["_tag": "Auto"], "force": false], timeout: 180)
                }
                await then()
            } catch { self.error = error.localizedDescription }
        }
    }
}

private func gigabytes(_ bytes: Double?) -> String {
    guard let bytes else { return "–" }
    if bytes == 0 { return "none" }
    return bytes < 1e9 ? String(format: "%.0f MB", bytes / 1e6) : String(format: "%.1f GB", bytes / 1e9)
}

struct VersionsView: View {
    let modelId: String
    @ObservedObject var pages: PagesStore
    @StateObject private var store = VersionsStore()

    private var sorted: [Version] { store.versions.sorted { $0.downloadBytes < $1.downloadBytes } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.title).font(.serif(36))
                    Text(machine).font(.sans(13)).foregroundStyle(Palette.soft)
                }
                Spacer()
                if let name = store.scanning {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Reading \(name)…").font(.sans(12.5)).foregroundStyle(Palette.soft) }
                } else if store.repositories.contains(where: { !store.scanned.contains($0) }) {
                    Button("Show every version on Hugging Face") { Task { await store.scanRepositories() } }.buttonStyle(EdgeButton(kind: .primary))
                }
            }
            Text("In memory is what the model takes while loaded, context included. From SSD is what it reads from disk as it runs instead. Click a version to see other context sizes.")
                .font(.sans(12.5)).foregroundStyle(Palette.faint)
            if let error = store.error { Text(error).font(.sans(13)).foregroundStyle(Palette.clayText) }
            header
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(sorted) { version in
                        Palette.line.frame(height: 1)
                        row(version)
                        if store.expanded == version.id { contexts }
                    }
                }.card(22)
            }
        }
        .padding(24).frame(minWidth: 1000, minHeight: 560)
        .background(Palette.page).foregroundStyle(Palette.text).tint(Palette.clay)
        .task { await pages.refreshModels(); await store.load(modelId) }
    }

    private var machine: String {
        let memory = systemMemory()
        let usable = pages.hardware?.unifiedGpuCapacityBytes
        return "This Mac: \(Int(memory.total / 1_073_741_824)) GB memory"
            + (usable.map { ", \(gigabytes($0)) usable by a model" } ?? "")
            + ", \(gigabytes(memory.used)) in use now"
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("VERSION").frame(maxWidth: .infinity, alignment: .leading)
            Text("DOWNLOAD").frame(width: 80, alignment: .trailing)
            Text("IN MEMORY").frame(width: 90, alignment: .trailing)
            Text("FROM SSD").frame(width: 80, alignment: .trailing)
            Text("CONTEXT").frame(width: 64, alignment: .trailing)
            Text("WORDS/S").frame(width: 60, alignment: .trailing)
            Text("FIT").frame(width: 120, alignment: .leading)
            Color.clear.frame(width: 96, height: 1)
        }
        .font(.mono(10.5)).kerning(1).foregroundStyle(Palette.faint).padding(.horizontal, 16)
    }

    private func row(_ version: Version) -> some View {
        let assessment = version.assessment
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: store.expanded == version.id ? "chevron.down" : "chevron.right").font(.system(size: 9)).foregroundStyle(Palette.faint)
                    Text(version.name).font(.sans(14, .medium)).lineLimit(1)
                }
                Text(version.origin).font(.mono(10.5)).foregroundStyle(Palette.faint).lineLimit(1).truncationMode(.middle)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(gigabytes(version.downloadBytes)).frame(width: 80, alignment: .trailing)
            VStack(alignment: .trailing, spacing: 1) {
                Text(gigabytes(assessment?.memoryBytes))
                if let short = assessment?.deficitBytes { Text("\(gigabytes(short)) short").font(.mono(10.5)).foregroundStyle(Palette.clayText) }
            }.frame(width: 90, alignment: .trailing).help(breakdown(assessment))
            Text(gigabytes(assessment?.diskBytes)).frame(width: 80, alignment: .trailing)
            Text(assessment?.served?.contextLength.map(contextLabel) ?? "–").frame(width: 64, alignment: .trailing)
            Text(assessment?.wordsPerSecond.map { "~\($0)" } ?? "–").frame(width: 60, alignment: .trailing)
            Group {
                if let assessment { FitPill(fit: version.supported ? Fit(assessment, unifiedBytes: pages.hardware?.unifiedGpuCapacityBytes) : .unsupported) }
            }.frame(width: 120, alignment: .leading)
            action(version).frame(width: 96, alignment: .trailing)
        }
        .font(.mono(12.5)).padding(.horizontal, 16).padding(.vertical, 9)
        .contentShape(Rectangle()).onTapGesture { store.toggle(version) }
    }

    private func breakdown(_ assessment: Assessment?) -> String {
        guard let parts = assessment?.memory?.breakdown else { return "" }
        return "Weights \(gigabytes(parts.weightsBytes)) · context \(gigabytes(parts.contextBytes)) · overhead \(gigabytes(parts.overheadBytes))"
    }

    @ViewBuilder private func action(_ version: Version) -> some View {
        if case .catalog(let model) = version.source, model.acquisitionState._tag != "NotInstalled" {
            Text(model.usable ? "On this Mac" : model.acquisitionState._tag == "InstallFailed" ? "Download failed" : "Downloading")
                .font(.sans(12.5)).foregroundStyle(model.failureText == nil ? Palette.sageText : Palette.clayText)
                .help(model.failureText ?? "")
        } else {
            Button("Download") { store.download(version) { await pages.refreshModels(); await store.load(modelId) } }
                .buttonStyle(EdgeButton(height: 30))
                .disabled(!version.supported || version.assessment?._tag != "Fits")
        }
    }

    private var contexts: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let rungs = store.rungs {
                if rungs.isEmpty { Text("No other context sizes to show.") }
                ForEach(rungs) { rung in
                    HStack(spacing: 12) {
                        Text("\(contextLabel(rung.tokens)) context").frame(width: 120, alignment: .leading)
                        Text("in memory \(gigabytes(rung.memoryBytes))").frame(width: 160, alignment: .leading)
                        Text("from SSD \(gigabytes(rung.placement.map { $0.diskBytes + ($0.lookupDiskBytes ?? 0) }))").frame(width: 150, alignment: .leading)
                        Text(rung.fits ? "fits" : "\(gigabytes(rung.shortfallBytes)) short").foregroundStyle(rung.fits ? Palette.sageText : Palette.clayText)
                    }
                }
            } else {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Working out other context sizes…") }
            }
        }
        .font(.mono(12)).foregroundStyle(Palette.soft)
        .padding(.horizontal, 32).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).background(Palette.inset)
    }
}

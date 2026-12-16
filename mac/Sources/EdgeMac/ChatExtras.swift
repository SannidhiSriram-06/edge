import SwiftUI

struct Starter: Codable, Equatable { let name: String; let systemPrompt: String }

private let builtInStarters = [
    Starter(name: "Patient tutor", systemPrompt: "You are a patient tutor. Explain one step at a time in plain words, check understanding before moving on, and never make the learner feel slow."),
    Starter(name: "Code reviewer", systemPrompt: "You are a careful code reviewer. Point out bugs first, then risks, then style. Be specific, quote the line, and suggest the smallest fix."),
]

@MainActor final class StarterStore: ObservableObject {
    @Published var saved: [Starter] = (UserDefaults.standard.data(forKey: "starters")).flatMap { try? JSONDecoder().decode([Starter].self, from: $0) } ?? [] {
        didSet { if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "starters") } }
    }
    @Published var adding = false
    @Published var name = ""
    @Published var instructions = ""
}

/// Personas a new chat can start as; choosing none leaves the model's own instructions.
struct Starters: View {
    @ObservedObject var store: ChatStore
    @StateObject private var starters = StarterStore()

    var body: some View {
        HStack(spacing: 8) {
            ForEach(builtInStarters + starters.saved, id: \.name) { starter in
                let chosen = store.settings.systemPrompt == starter.systemPrompt
                Button(starter.name) {
                    store.settings.systemPrompt = chosen
                        ? (store.model.flatMap { store.defaults[$0]?.settings.systemPrompt } ?? ResponseSettings().systemPrompt)
                        : starter.systemPrompt
                }
                .buttonStyle(EdgeButton(kind: chosen ? .primary : .secondary, height: 32))
                .help(starter.systemPrompt)
                .contextMenu { if starters.saved.contains(starter) { Button("Delete") { starters.saved.removeAll { $0 == starter } } } }
            }
            Button { starters.adding = true } label: { Label("New starter", systemImage: "plus") }.buttonStyle(EdgeButton(kind: .ghost, height: 32))
        }
        .popover(isPresented: $starters.adding) {
            VStack(alignment: .leading, spacing: 10) {
                Text("New starter").font(.serif(26))
                TextField("Name", text: $starters.name).textFieldStyle(.roundedBorder)
                Text("How should the model behave?").font(.sans(12)).foregroundStyle(Palette.soft)
                TextEditor(text: $starters.instructions).font(.sans(13)).frame(height: 100)
                Button("Save starter") {
                    let starter = Starter(name: starters.name.trimmingCharacters(in: .whitespaces), systemPrompt: starters.instructions.trimmingCharacters(in: .whitespacesAndNewlines))
                    starters.saved = starters.saved.filter { $0.name != starter.name } + [starter]
                    store.settings.systemPrompt = starter.systemPrompt
                    starters.name = ""; starters.instructions = ""; starters.adding = false
                }
                .buttonStyle(EdgeButton(kind: .primary))
                .disabled(starters.name.trimmingCharacters(in: .whitespaces).isEmpty || starters.instructions.trimmingCharacters(in: .whitespaces).isEmpty)
            }.padding(18).frame(width: 340)
        }
    }
}

/// What fills the context window: the engine's total, split by the length of each part's text.
struct ContextBreakdown: View {
    @ObservedObject var store: ChatStore

    var body: some View {
        let reply = store.messages.last { $0.type == "assistant" && $0.end?.usage != nil }
        let used = reply?.end?.usage.map { $0.promptTokens + $0.completionTokens } ?? 0
        var parts: [(String, Int)] = [
            ("System prompt", (reply?.settings?.systemPrompt.count ?? 0) / 4),
            ("Your messages", store.messages.filter { $0.type == "user" }.reduce(0) { $0 + ($1.text?.count ?? 0) } / 4),
            ("Replies", store.messages.flatMap { $0.content ?? [] }.filter { $0.type == "text" }.reduce(0) { $0 + $1.text.count } / 4),
            ("Thinking", store.messages.flatMap { $0.content ?? [] }.filter { $0.type == "reasoning" }.reduce(0) { $0 + $1.text.count } / 4),
            ("Folder passages", store.messages.compactMap(\.sources).flatMap(\.passages).reduce(0) { $0 + $1.text.count } / 4),
        ]
        let estimated = parts.reduce(0) { $0 + $1.1 }
        if estimated > used && estimated > 0 { parts = parts.map { ($0.0, $0.1 * used / estimated) } }
        parts.append(("Other", max(0, used - parts.reduce(0) { $0 + $1.1 })))
        return VStack(alignment: .leading, spacing: 6) {
            Text("Context: \(used.formatted()) of \((store.currentModel?.context_length ?? 0).formatted()) tokens").font(.sans(13, .medium))
            ForEach(parts.filter { $0.1 > 0 }, id: \.0) { name, tokens in
                HStack { Text(name); Spacer(); Text("~\(tokens.formatted())") }.font(.mono(12)).foregroundStyle(Palette.soft)
            }
        }.padding(16).frame(width: 280)
    }
}

/// The pages a web search gave a message, read back from the stored results.
struct WebSources: View {
    let chatId: String
    let attachmentId: String
    @StateObject private var model = WebSourceList()

    var body: some View {
        Button { model.open.toggle() } label: { Pill(text: model.links.isEmpty ? "Web search" : "Web search · \(model.links.count) sources", icon: "globe") }
            .buttonStyle(.plain)
            .popover(isPresented: $model.open) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(model.links.enumerated()), id: \.offset) { index, link in
                        Link("[\(index + 1)] \(link.title)", destination: link.url).font(.sans(13))
                    }
                }.padding(16).frame(width: 380, alignment: .leading)
            }
            .task {
                let content: AttachmentContent? = try? await Service.shared.query("ReadChatAttachment", ["chatId": chatId, "attachmentId": attachmentId])
                let lines = (content?.text ?? "").components(separatedBy: "\n")
                model.links = lines.indices.dropLast().compactMap { index in
                    guard lines[index].first == "[", let close = lines[index].firstIndex(of: "]"), Int(lines[index].dropFirst().prefix(upTo: close)) != nil,
                          let url = URL(string: lines[index + 1]), url.scheme == "https" || url.scheme == "http" else { return nil }
                    return (String(lines[index][lines[index].index(after: close)...]).trimmingCharacters(in: .whitespaces), url)
                }
            }
    }
}
@MainActor final class WebSourceList: ObservableObject {
    @Published var links: [(title: String, url: URL)] = []
    @Published var open = false
}

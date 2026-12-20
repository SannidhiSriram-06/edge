import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct Upload: Identifiable {
    let id = UUID()
    let name: String
    let json: [String: Any]

    init(name: String, text: String) {
        self.name = name
        json = ["type": "raw_text_file", "data": Data(text.utf8).base64EncodedString(), "filename": name]
    }

    init(url: URL) throws {
        name = url.lastPathComponent
        let data = try Data(contentsOf: url)
        let type = UTType(filenameExtension: url.pathExtension)
        let limit = { (bytes: Int, what: String) throws in
            if data.count > bytes { throw ServiceError(message: "\(url.lastPathComponent) is larger than the \(what) limit.") }
        }
        if let mime = type?.preferredMIMEType, ["image/png", "image/jpeg", "image/webp", "image/gif"].contains(mime) {
            try limit(8 << 20, "8 MB image")
            let size = NSBitmapImageRep(data: data)
            json = ["type": "raw_image_file", "data": data.base64EncodedString(), "filename": name, "mediaType": mime,
                    "width": size?.pixelsWide ?? 0, "height": size?.pixelsHigh ?? 0]
        } else if type?.conforms(to: .pdf) == true {
            try limit(25 << 20, "25 MB document")
            json = ["type": "raw_file", "data": data.base64EncodedString(), "filename": name, "mediaType": "application/pdf"]
        } else {
            try limit(500 << 10, "500 KB text file")
            json = ["type": "raw_text_file", "data": data.base64EncodedString(), "filename": name]
        }
    }
}

/// The app's one store of chat state: the list, the open chat's watch, and the next request's draft.
@MainActor final class ChatStore: ObservableObject {
    @Published var chats: [ChatSummary] = []
    @Published var hasMore = false
    @Published var selected: String?
    @Published var messages: [Message] = []
    @Published var live: LiveResponse?
    @Published var models: [ServableModels.Model] = []
    @Published var defaults: [String: ModelDefaults] = [:]
    @Published var model: String?
    @Published var effort: String?
    @Published var settings = ResponseSettings()
    @Published var draft = ""
    @Published var uploads: [Upload] = []
    @Published var error: String?
    @Published var search = ""
    /// The folder the next message searches: `nil` follows the last message's, "" searches none.
    @Published var folderChoice: String?
    @Published var factReports: [String: FactReport] = [:]
    @Published var checking: Set<String> = []
    @Published var webSearch = false
    @Published var searchingWeb = false
    @Published var compareModel: String?
    /// The second reply to ask for once the first has finished: one model runs at a time.
    private var pendingCompare: (chat: String, model: String)?

    private var watch: Task<Void, Never>?
    private var limit = 50

    var running: Bool { messages.last(where: { $0.type == "assistant" }).map { $0.end == nil } ?? false }
    var title: String { chats.first { $0.id == selected }?.title ?? "New chat" }
    var loaded: Bool { AppModel.shared.pages.models.contains { $0.acquisitionState.residencyState?._tag == "Ready" } }
    /// The folder passages given to the message a reply answers, which its `[n]` cite.
    func sources(for reply: Message) -> MessageSources? {
        guard let index = messages.firstIndex(where: { $0.id == reply.id }) else { return nil }
        return messages[..<index].last(where: { $0.type == "user" })?.sources
    }
    var currentModel: ServableModels.Model? { models.first { $0.id == model } }
    var folder: String? {
        let chosen = folderChoice ?? messages.last(where: { $0.type == "user" })?.sources?.folder ?? ""
        return chosen.isEmpty ? nil : chosen
    }
    /// How much of the model's context the latest reply used.
    var contextUsed: Double? {
        guard let usage = messages.last(where: { $0.type == "assistant" })?.end?.usage, let length = currentModel?.context_length, length > 0 else { return nil }
        return min(1, Double(usage.promptTokens + usage.completionTokens) / Double(length))
    }

    /// The transcript with the running response's not-yet-recorded output appended.
    var transcript: [Message] {
        guard let live, let pending = live.pending else { return messages }
        return messages.map { message in
            guard message.id == live.id else { return message }
            var copy = message
            var content = copy.content ?? []
            if content.last?.type == pending.type { content[content.count - 1].text += pending.text }
            else { content.append(pending) }
            copy.content = content
            return copy
        }
    }

    func perform(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() }
            catch { self.error = error.localizedDescription }
        }
    }

    func refresh() async {
        do {
            let page: ChatPage = try await Service.shared.query("ListChats", ["offset": 0, "limit": min(limit, 100)])
            chats = page.chats
            hasMore = page.hasMore && limit < 100
            let served: ServableModels = try await Service.shared.query("ListServableModels")
            models = served.data
            defaults = try await Service.shared.query("ListChatModelDefaults")
            if model == nil, let first = models.first { choose(model: chats.isEmpty ? first.id : (UserDefaults.standard.string(forKey: "model") ?? first.id)) }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func more() { limit = 100; Task { await refresh() } }

    func choose(model id: String) {
        model = id
        UserDefaults.standard.set(id, forKey: "model")
        if let saved = defaults[id] { settings = saved.settings; effort = saved.reasoningEffort }
        else { effort = currentModel?.reasoning?.default_effort }
    }

    func newChat() {
        watch?.cancel()
        pendingCompare = nil; compareModel = nil
        selected = nil; messages = []; live = nil; error = nil; folderChoice = nil
        if let model { choose(model: model) }
    }

    func open(_ id: String) {
        guard id != selected else { return }
        watch?.cancel()
        pendingCompare = nil; compareModel = nil
        selected = id; messages = []; live = nil; error = nil; folderChoice = nil
        follow(id, adopting: true)
    }

    private func compareIfDue(_ chat: String) {
        guard let pending = pendingCompare, pending.chat == chat, let last = messages.last(where: { $0.type == "assistant" }), let end = last.end else { return }
        pendingCompare = nil
        if end.outcome.type == "finished" { retry(with: pending.model) }
    }

    /// Follows a chat until another is opened, reconnecting if the stream drops.
    private func follow(_ id: String, adopting: Bool) {
        watch = Task {
            var adopt = adopting
            while !Task.isCancelled && selected == id {
                do {
                    for try await update in Service.shared.subscribe("WatchChat", ["chatId": id], as: ChatUpdate.self) {
                        guard selected == id else { return }
                        switch update.type {
                        case "snapshot": messages = update.snapshot
                        case "changed":
                            for change in update.changes {
                                if change.index < messages.count { messages[change.index] = change.message }
                                else { messages.append(change.message) }
                            }
                        default: newChat(); await refresh(); return
                        }
                        if let next = update.live { live = next }
                        compareIfDue(id)
                        if adopt, let last = messages.last(where: { $0.type == "assistant" }) {
                            adopt = false
                            model = last.model; effort = last.reasoningEffort
                            if let used = last.settings { settings = used }
                        }
                        if update.chat != nil { await refresh() }
                    }
                } catch {
                    if Task.isCancelled { return }
                    self.error = error.localizedDescription
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func request(_ model: String) -> [String: Any] {
        var payload: [String: Any] = ["responseId": newIdentifier(), "model": model, "settings": settings.json]
        if let effort { payload["reasoningEffort"] = effort }
        return payload
    }

    func send() {
        let text = draft, attached = uploads
        guard !running, !searchingWeb, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attached.isEmpty else { return }
        guard let model else { error = "Choose a model first."; return }
        let existing = selected, chatId = existing ?? newIdentifier()
        var payload = request(model)
        payload["chatId"] = chatId
        payload["messageId"] = newIdentifier()
        payload["text"] = text
        payload["uploads"] = attached.map(\.json)
        if let folder { payload["folder"] = folder }
        draft = ""; uploads = []; error = nil
        let searching = webSearch && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let compared = compareModel == model ? nil : compareModel
        searchingWeb = searching
        Task {
            defer { searchingWeb = false }
            do {
                if searching {
                    let results = try await WebSearch.search(text)
                    payload["uploads"] = (attached + [results]).map(\.json)
                }
                if let compared { pendingCompare = (chatId, compared) }
                try await Service.shared.call(existing == nil ? "StartChat" : "SendChatMessage", payload)
                if existing == nil { selected = chatId; follow(chatId, adopting: false) }
                await refresh()
            } catch {
                self.error = error.localizedDescription
                pendingCompare = nil
                draft = text; uploads = attached
            }
        }
    }

    func stop() {
        guard let chatId = selected, let response = messages.last(where: { $0.type == "assistant" && $0.end == nil }) else { return }
        perform { try await Service.shared.call("StopChatResponse", ["chatId": chatId, "responseId": response.id]) }
    }

    /// Asks again. With another model, both replies show side by side until one is kept.
    func retry(with other: String? = nil) {
        guard let chatId = selected, let model = other ?? model, let last = messages.last(where: { $0.type == "assistant" }) else { return }
        var payload = request(model)
        if other != nil {
            payload["settings"] = (defaults[model]?.settings ?? settings).json
            payload["reasoningEffort"] = defaults[model]?.reasoningEffort
        }
        payload["chatId"] = chatId
        payload["replaces"] = last.id
        perform { try await Service.shared.call("RetryChatResponse", payload) }
    }

    func keep(_ responseId: String) {
        guard let chatId = selected else { return }
        perform { try await Service.shared.call("KeepChatResponse", ["chatId": chatId, "responseId": responseId]) }
    }

    func rename(_ chat: ChatSummary, to title: String) {
        perform {
            try await Service.shared.call("RenameChat", ["chatId": chat.id, "from": chat.title, "title": title])
            await self.refresh()
        }
    }

    func remove(_ id: String) {
        perform {
            try await Service.shared.call("RemoveChat", ["chatId": id])
            if self.selected == id { self.newChat() }
            await self.refresh()
        }
    }

    func removeAll() {
        perform {
            try await Service.shared.call("RemoveAllChats")
            self.newChat()
            await self.refresh()
        }
    }

    func saveDefaults() {
        guard let model else { return }
        var values: [String: Any] = ["settings": settings.json]
        if let effort { values["reasoningEffort"] = effort }
        perform {
            try await Service.shared.call("SaveChatModelDefaults", ["model": model, "defaults": values])
            await self.refresh()
        }
    }

    func clearDefaults() {
        guard let model else { return }
        perform {
            try await Service.shared.call("ClearChatModelDefaults", ["model": model])
            await self.refresh()
            self.settings = ResponseSettings()
        }
    }

    /// A dropped folder is searched; dropped files are attached.
    func drop(_ urls: [URL]) {
        let folders = urls.filter(\.hasDirectoryPath)
        if let folder = folders.first { folderChoice = folder.path }
        add(urls.filter { !$0.hasDirectoryPath })
    }

    /// The latest finished reply, which is what a fact check checks.
    var checkable: Message? {
        guard let last = messages.last(where: { $0.type == "assistant" }), last.end != nil,
              last.content?.contains(where: { $0.type == "text" && !$0.text.isEmpty }) == true else { return nil }
        return last
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose a folder to search when answering"
        if panel.runModal() == .OK, let url = panel.url { folderChoice = url.path }
    }

    func checkFacts(_ reply: Message) {
        guard let index = messages.firstIndex(where: { $0.id == reply.id }),
              let question = messages[..<index].last(where: { $0.type == "user" })?.text else { return }
        let answer = (reply.content ?? []).filter { $0.type == "text" }.map(\.text).joined()
        checking.insert(reply.id)
        Task {
            do { factReports[reply.id] = try await Service.shared.query("CheckAnswerFacts", ["question": question, "answer": answer], timeout: 120) }
            catch { self.error = error.localizedDescription }
            checking.remove(reply.id)
        }
    }

    func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(title.prefix(60)).md".replacingOccurrences(of: "/", with: "-")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = messages.map { message in
            message.type == "user" ? "## You\n\n\(message.text ?? "")"
                : "## Edge\n\n\((message.content ?? []).filter { $0.type == "text" }.map(\.text).joined())"
        }.joined(separator: "\n\n")
        do { try "# \(title)\n\n\(text)\n".write(to: url, atomically: true, encoding: .utf8) }
        catch { self.error = error.localizedDescription }
    }

    /// An image on the pasteboard becomes an attachment; anything else is left to the text field.
    func pasteImage() -> Bool {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { add(urls); return true }
        guard board.string(forType: .string) == nil, let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return false }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Pasted image.png")
        do { try png.write(to: url); add([url]); try FileManager.default.removeItem(at: url) }
        catch { self.error = error.localizedDescription }
        return true
    }

    func attach() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        add(panel.urls)
    }

    func add(_ urls: [URL]) {
        do {
            for url in urls {
                guard uploads.count < 20 else { throw ServiceError(message: "A message takes at most 20 files.") }
                uploads.append(try Upload(url: url))
            }
        } catch { self.error = error.localizedDescription }
    }
}

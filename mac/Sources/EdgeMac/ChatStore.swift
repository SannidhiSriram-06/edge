import EdgeKit
import Foundation

/// A model the agent can run on, from `ListServableModels`.
struct Servable: Identifiable, Equatable {
  let id: String, name: String, efforts: [String], mandatory: Bool, defaultEffort: String?

  init(_ model: J) {
    let reasoning = model["reasoning"]
    id = model["id"].string
    name = model["name"].string
    efforts = reasoning["supported_efforts"].array.map(\.string)
    mandatory = reasoning["mandatory"].bool
    defaultEffort = reasoning["default_effort"].exists ? reasoning["default_effort"].string : nil
  }
}

/// What is typed but not sent. It is apart from `ChatStore`, so a keystroke doesn't redraw the transcript.
@MainActor
final class Composing: ObservableObject {
  @Published var drafts = Drafts()
}

/// The open conversation and the one being written. The service owns both the agent and the history.
@MainActor
final class ChatStore: ObservableObject {
  private let service: Service
  @Published private(set) var sessionID: String?
  @Published private(set) var view: SessionView? { didSet { revision += 1 } }
  /// Counts updates of the view, for the transcript to follow.
  @Published private(set) var revision = 0
  /// Whether the transcript stays at its end as it grows.
  var follow = true
  /// The transcript rows that are open, and the pages of saved output being read.
  @Published private(set) var opened: Set<String> = []
  @Published private(set) var pages: [String: (offset: Int, total: Int, text: String)] = [:]
  let composing = Composing()
  @Published private(set) var sending = false
  @Published var error: String?
  @Published private(set) var models: [Servable] = []
  @Published private(set) var saved: JSON = .object([:])
  @Published private(set) var recents: [Recent] = []
  @Published private(set) var moreRecents = false
  @Published var renaming: Recent?
  @Published var newTitle = ""
  @Published var removing: Recent?
  private var wanted = 30
  private var changes: Task<Void, Never>?
  /// The settings screen's controls for the selected model. Its temperature is none while the model's own applies.
  @Published private(set) var temperature: Double?
  @Published var temperatureShown = 1.0
  @Published var maxTokensShown = ""
  private var sampling: JSON = .object([:])
  private var settingsModel: String?
  /// What a new chat will start with.
  @Published private var newMode: Mode?
  @Published private(set) var defaultMode: Mode?
  @Published private var newEffort: String?
  @Published var folder: String { didSet { UserDefaults.standard.set(folder, forKey: "folder") } }
  @Published var model = UserDefaults.standard.string(forKey: "model") ?? "" {
    didSet { UserDefaults.standard.set(model, forKey: "model") }
  }
  private var watching: Task<Void, Never>?
  /// Raised whenever another conversation is shown, so a late answer can tell.
  private var shown = 0

  init(service: Service) {
    self.service = service
    var directory: ObjCBool = false
    let last = UserDefaults.standard.string(forKey: "folder") ?? ""
    folder = FileManager.default.fileExists(atPath: last, isDirectory: &directory) && directory.boolValue ? last : NSHomeDirectory()
  }

  var mode: Mode { sessionID == nil ? newMode ?? defaultMode ?? .readOnly : view?.config.mode ?? .readOnly }
  var running: Bool { view?.session.running ?? false }
  var workingFolder: String { view?.session.cwd ?? folder }
  var selected: Servable? {
    let wanted = view?.config.model ?? view?.model ?? model
    return models.first { $0.id == wanted } ?? (sessionID == nil ? models.first : nil)
  }
  var reasoning: String? {
    guard let selected else { return nil }
    let stored = saved[selected.id]?["reasoningEffort"]
    var fallback = selected.defaultEffort
    if case .string(let value)? = stored { fallback = value }
    return effort(offered: selected.efforts, mandatory: selected.mandatory,
      selected: sessionID == nil ? newEffort : view?.config.reasoningEffort, fallback: fallback)
  }
  func canSend(_ text: String) -> Bool {
    !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selected != nil && !sending && (sessionID == nil || view != nil)
  }

  func setDefaultMode(_ mode: Mode) {
    defaultMode = mode
    run("SetDefaultChatMode", ["mode": mode.rawValue])
  }

  /// Reads what can change behind the app's back.
  func refresh() async throws {
    models = try await service.call("ListServableModels")["data"].array.map(Servable.init)
    saved = try await service.value("ListModelDefaults")
    defaultMode = Mode(rawValue: try await service.call("GetDefaultChatMode").string)
    // The list is also read here, in case a change went unannounced.
    try await list()
    watchList()
  }

  /// Keeps the list current as the service names it changed.
  private func watchList() {
    guard changes == nil else { return }
    changes = Task {
      do {
        for try await change in service.stream("StreamChanges") {
          if change["operation"] == .string("ListSessions") { try? await list() }
        }
      } catch {
        self.error = error.localizedDescription
      }
      changes = nil
    }
  }

  func list() async throws {
    var sessions: [Recent] = [], more = false
    repeat {
      let page = try await service.call("ListSessions", ["offset": sessions.count, "limit": min(100, wanted - sessions.count)])
      guard let raw = page["sessions"].raw, let data = try? JSONSerialization.data(withJSONObject: raw),
        let found = try? JSONDecoder().decode([Recent].self, from: data)
      else { preconditionFailure("unreadable conversation list") }
      sessions += found
      more = page["hasMore"].bool
    } while more && sessions.count < wanted
    (recents, moreRecents) = (sessions, more)
  }

  func showMore() {
    wanted += 30
    Task { try? await list() }
  }

  func rename() {
    let title = String(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
    if let renaming, !title.isEmpty, title != renaming.title {
      run("RenameSession", ["sessionId": renaming.id, "from": renaming.title, "title": title])
    }
    renaming = nil
  }

  /// The chat stays open until the service has removed it.
  func remove(_ chat: Recent) {
    run("RemoveSession", ["sessionId": chat.id]) { [self] in
      if chat.id == sessionID { new() }
    }
  }

  /// A command on the list, which holds whichever chat is shown.
  private func run(_ tag: String, _ payload: [String: Any], then: @escaping () -> Void = {}) {
    Task {
      do {
        _ = try await service.call(tag, payload)
        then()
      } catch {
        self.error = error.localizedDescription
      }
      try? await list()
    }
  }

  /// What is saved for the selected model.
  private var savedHere: JSON? { selected.flatMap { saved[$0.id] } }
  var savedReasoning: String? {
    guard let selected else { return nil }
    var stored: String?
    if case .string(let value)? = savedHere?["reasoningEffort"] { stored = value }
    return effort(offered: selected.efforts, mandatory: selected.mandatory, selected: stored, fallback: selected.defaultEffort)
  }
  private var savedMaxTokens: Int? {
    if case .number(let value)? = savedHere?["settings"]?["maxOutputTokens"] { return Int(value) }
    return nil
  }

  func loadSettings() async {
    guard let id = selected?.id else { return }
    do {
      saved = try await service.value("ListModelDefaults")
      sampling = try await readSampling(id)
      settingsModel = id
      showSampling()
      maxTokensShown = savedMaxTokens.map(String.init) ?? ""
    } catch {
      self.error = error.localizedDescription
    }
  }

  private func readSampling(_ id: String) async throws -> JSON {
    let answer = try await service.call("GetModelSampling", ["modelId": id])
    return try JSONDecoder().decode(JSON.self, from: JSONSerialization.data(withJSONObject: answer["sampling"].raw ?? [String: Any]()))
  }

  private func showSampling() {
    if case .number(let value)? = sampling["temperature"] { temperature = value } else { temperature = nil }
    temperatureShown = temperature ?? 1
  }

  func setTemperature(_ value: Double?) {
    guard let id = settingsModel else { return }
    sampling = withTemperature(sampling, value.map { ($0 * 10).rounded() / 10 })
    showSampling()
    save("SetModelSampling", ["modelId": id, "sampling": sampling.foundation])
  }

  private func saveDefaults(reasoningEffort: String?, maxOutputTokens: Int?) {
    guard let id = selected?.id else { return }
    Task {
      do {
        let defaults = modelDefaults(saved[id], sampling: try await readSampling(id), reasoningEffort: reasoningEffort, maxOutputTokens: maxOutputTokens)
        _ = try await service.call("SaveModelDefaults", ["model": id, "defaults": defaults.foundation])
        saved = try await service.value("ListModelDefaults")
      } catch {
        self.error = error.localizedDescription
        await loadSettings()
      }
    }
  }

  private var storedReasoning: String? {
    if case .string(let value)? = savedHere?["reasoningEffort"] { return value }
    return nil
  }

  func saveReasoning(_ level: String) { saveDefaults(reasoningEffort: level, maxOutputTokens: savedMaxTokens) }

  /// An empty field goes back to the model's own limit; anything that isn't a limit is put back.
  func saveMaxTokens() {
    let value: Int?
    switch tokenLimit(maxTokensShown) {
    case .modelDefault: value = nil
    case .limit(let limit): value = limit
    case .invalid:
      maxTokensShown = savedMaxTokens.map(String.init) ?? ""
      return
    }
    maxTokensShown = value.map(String.init) ?? ""
    if value != savedMaxTokens { saveDefaults(reasoningEffort: storedReasoning, maxOutputTokens: value) }
  }

  private func save(_ tag: String, _ payload: [String: Any]) {
    Task {
      do {
        _ = try await service.call(tag, payload)
      } catch {
        self.error = error.localizedDescription
        await loadSettings()
      }
    }
  }

  func open(_ id: String) {
    // A chat whose watch ended with an error is watched again when it is chosen.
    guard id != sessionID || watching == nil else { return }
    new()
    sessionID = id
    let opened = shown
    watching = Task {
      var mirror = SessionMirror()
      do {
        for try await value in service.stream("WatchSession", ["sessionId": id]) {
          if opened != shown { return }
          do {
            view = try mirror.receive(JSONDecoder().decode(WatchEvent.self, from: JSONEncoder().encode(value)))
          } catch {
            // The service speaks this version, so an update that can't be read is a bug.
            preconditionFailure("unreadable session update: \(error)")
          }
          if view == nil { new(); return }
        }
      } catch {
        if opened != shown { return }
        if (error as? ServiceFailure)?.tag == "SessionNotFound" { new() }
        watching = nil
        self.error = error.localizedDescription
      }
    }
  }

  /// Leaves the open conversation for an empty one.
  func new() {
    watching?.cancel()
    watching = nil
    shown += 1
    (sessionID, view, newMode, newEffort, sending) = (nil, nil, nil, nil, false)
    (opened, pages, follow) = ([], [:], true)
  }

  func send() {
    let origin = sessionID, text = composing.drafts[origin]
    guard canSend(text), let selected else { return }
    let ids = composing.drafts.ids(for: text, in: origin) ?? SentIDs(session: origin ?? newID(), message: newID())
    let id = ids.session, opened = shown
    let payload = sendPayload(session: id, message: ids.message, text: text, mode: mode, cwd: workingFolder,
      model: selected.id, reasoningEffort: reasoning, saved: saved[selected.id])
    composing.drafts[origin] = ""
    sending = true
    follow = true
    Task {
      do {
        _ = try await service.call("SendMessage", payload)
        composing.drafts.sent(in: origin)
        // What was typed meanwhile goes with the chat it was typed in.
        if origin == nil && opened == shown {
          composing.drafts[id] = composing.drafts[nil]
          composing.drafts[nil] = ""
        }
        if opened == shown { sending = false; open(id) }
      } catch {
        self.error = error.localizedDescription
        composing.drafts.failed(text, in: origin, as: ids)
        if opened == shown { sending = false }
      }
    }
  }

  private func command(_ tag: String, _ payload: [String: Any], then: @escaping (J) -> Void = { _ in }) {
    Task {
      do {
        then(try await service.call(tag, payload))
      } catch {
        self.error = error.localizedDescription
      }
    }
  }

  private static func parts(_ message: J) -> [Part] {
    guard let raw = message["parts"].raw, let data = try? JSONSerialization.data(withJSONObject: raw),
      let parts = try? JSONDecoder().decode([Part].self, from: data)
    else { preconditionFailure("unreadable withdrawn message") }
    return parts
  }

  func stop() {
    guard let sessionID, let turn = view?.activeTurnId else { return }
    // The messages are withdrawn by now, so they return to their chat even if another is shown.
    command("StopTurn", ["sessionId": sessionID, "turnId": turn]) { [self] returned in
      let messages = returned.array.map(Self.parts)
      composing.drafts.restore(messages, into: sessionID)
      if let left = leftBehind(messages) { error = left }
    }
  }

  /// Opening or closing a row means reading there, so the transcript stops following its end.
  func toggle(_ row: String) {
    follow = false
    if opened.remove(row) == nil { opened.insert(row) }
  }

  func readOutput(_ blob: String, at offset: Int) {
    guard let sessionID else { return }
    follow = false
    let opened = shown
    command("ReadToolOutput", ["sessionId": sessionID, "blobId": blob, "offset": offset, "limit": 500]) { [self] page in
      guard opened == shown else { return }
      pages[blob] = (Int(page["offset"].double), Int(page["totalLines"].double), page["text"].string)
    }
  }

  func sendNow(_ message: String) {
    if let sessionID { command("SendNow", ["sessionId": sessionID, "messageId": message]) }
  }

  func edit(_ message: String) {
    if let sessionID {
      command("WithdrawMessage", ["sessionId": sessionID, "messageId": message]) { [self] returned in
        composing.drafts.restore([Self.parts(returned)], into: sessionID)
      }
    }
  }

  private func change(_ change: [String: Any]) {
    if let sessionID { command("SetSessionConfig", ["sessionId": sessionID, "change": change]) }
  }

  func setMode(_ mode: Mode) {
    if sessionID == nil { newMode = mode } else { change(["field": "mode", "mode": mode.rawValue]) }
  }

  /// The model new chats start with. The open chat keeps its own.
  func prefer(_ id: String) {
    model = id
    if sessionID == nil { newEffort = nil }
  }

  func setModel(_ id: String) {
    model = id
    newEffort = nil
    change(["field": "model", "model": id])
  }

  func setEffort(_ level: String) {
    if sessionID == nil { newEffort = level } else { change(["field": "reasoningEffort", "reasoningEffort": level]) }
  }
}

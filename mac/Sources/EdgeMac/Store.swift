import SwiftUI

struct Model: Identifiable {
  let id: String, name: String, variant: String
  let bytes: Double, memoryBytes: Double, diskBytes: Double, context: Double, tokensPerSecond: Double
  let installed: Bool, fits: Bool, streams: Bool
  /// Unloaded, Requested, Loading, Ready, Stopping or Failed for an installed model.
  let residency: String
  let downloading: Double?

  init(_ entry: J) {
    let product = entry["product"], acquisition = product["acquisitionState"], assessment = product["servingState"]["assessment"]
    id = product["modelId"].string
    name = product["presentation"]["displayName"].string
    variant = product["presentation"]["variantLabel"].string
    installed = acquisition.tag == "Installed" || acquisition.tag == "External"
    bytes = product["storageBytes"].double
    context = assessment["served"]["contextLength"].double
    fits = assessment.tag == "Fits"
    streams = assessment["residency"].tag == "Streamed"
    let placement = assessment["placement"]
    memoryBytes = placement.exists ? placement["deviceBytes"].double + placement["hostBytes"].double : assessment["memory"]["totalRequiredBytes"].double
    diskBytes = placement["diskBytes"].double
    tokensPerSecond = assessment["residency"]["performance"]["samples"].array.first?["estimatedTokensPerSecond"].double ?? 0
    residency = acquisition["residencyState"].tag
    let progress = acquisition["progress"]
    downloading = acquisition.tag == "Installing" || acquisition.tag == "Downloading"
      ? (progress["totalBytes"].double > 0 ? progress["completedBytes"].double / progress["totalBytes"].double : 0) : nil
  }
}

struct Pick: Identifiable { let id: String, name: String, rungs: [String], chosen: String }
struct Harness: Identifiable { let id: String, name: String, installed: Bool, connected: Bool }
struct Message: Identifiable { let id = UUID(); let role: String; var text: String }

enum Screen: Equatable { case chat, models, connections, settings }

@MainActor
final class Store: ObservableObject {
  let service = Service()
  @Published var screen = Screen.chat
  @Published var status = "Starting Edge…"
  @Published var error: String?
  @Published var models: [Model] = []
  @Published var picks: [Pick] = []
  @Published var harnesses: [Harness] = []
  @Published var usedMemory = 0.0
  @Published var totalMemory = Double(ProcessInfo.processInfo.physicalMemory)
  @Published var processor = ""
  @Published var chosen = UserDefaults.standard.string(forKey: "model") ?? ""
  @Published var messages: [Message] = []
  @Published var replying = false
  @Published var permissions = "full"
  @Published var toolCalls = 100
  @Published var instructions = ""
  // What is typed or opened on a screen. It lives here so it survives switching screens.
  @Published var draft = ""
  @Published var explore = false
  @Published var modelSearch = ""
  @Published var openPick: String?
  @Published var removing: Model?
  @Published var agentSearch = ""
  @Published var copied: String?
  @Published var settingsSection = "Chat"
  private var reply: Task<Void, Never>?
  private var ready = false

  var installed: [Model] { models.filter(\.installed) }
  var current: Model? { installed.first { $0.id == chosen } ?? installed.first }
  var loaded: Model? { installed.first { ["Requested", "Loading", "Ready", "Stopping"].contains($0.residency) } }

  func run() async {
    var tick = 0
    while !Task.isCancelled {
      do {
        if !ready {
          _ = try await service.connect()
          ready = true
          try await loadOnce()
        }
        let memory = try await service.call("GetSystemMemory")
        if memory.tag == "Available" { usedMemory = memory["usedBytes"].double; totalMemory = memory["totalBytes"].double }
        // The catalog is large: read it often only while something in it is changing.
        let changing = installed.contains { ["Requested", "Loading", "Stopping"].contains($0.residency) } || models.contains { $0.downloading != nil }
        if tick % (changing ? 1 : 4) == 0 { try await loadModels() }
        status = loaded.map { $0.residency == "Ready" ? "\($0.name) loaded" : "Loading \($0.name)…" } ?? "No model loaded"
      } catch {
        ready = false
        status = error.localizedDescription
      }
      tick += 1
      try? await Task.sleep(nanoseconds: 5_000_000_000)
    }
  }

  private func loadOnce() async throws {
    let machine = try await service.call("GetLocalInferenceEnvironment")
    processor = machine["processor"].string
    try await loadModels()
    let recommendations = try await service.call("GetRecommendations")
    picks = recommendations["models"].array.map { Pick(id: $0["base"].string, name: $0["name"].string, rungs: $0["rungs"].array.map(\.string), chosen: $0["chosen"].string) }
    permissions = try await service.call("GetDefaultChatMode").string
    toolCalls = Int(try await service.call("GetMaxToolCallsPerTurn")["maxToolCallsPerTurn"].double)
    instructions = try await service.call("GetChatInstructions")["instructions"].string
  }

  func loadModels() async throws {
    models = try await service.call("GetModelCatalog")["models"].array.map(Model.init)
  }

  func loadHarnesses() async {
    await attempt {
      // The connection stream wraps each state in a payload event.
      let event = try await service.call("WatchHarnessConnections")
      let state = event["payload"].exists ? event["payload"] : event
      harnesses = state["connections"].array.map {
        Harness(id: $0["id"].string, name: $0["name"].string, installed: $0["installed"].bool, connected: $0["managed"].bool)
      }
    }
  }

  private func attempt(_ work: () async throws -> Void) async {
    do { try await work() } catch { self.error = error.localizedDescription }
  }

  func act(_ tag: String, _ payload: [String: Any]) {
    Task {
      await attempt {
        _ = try await service.call(tag, payload)
        try await loadModels()
      }
      if tag.hasSuffix("Harness") { await loadHarnesses() }
    }
  }

  func choose(_ id: String) { chosen = id; UserDefaults.standard.set(id, forKey: "model") }

  func newChat() { stopReply(); messages = []; screen = .chat }
  func stopReply() { reply?.cancel(); reply = nil; replying = false }

  /// Streams a reply from the service's OpenAI-compatible endpoint, which loads the model if needed.
  func send(_ text: String) {
    guard let model = current, !replying, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    messages.append(Message(role: "user", text: text))
    let defaults = UserDefaults.standard
    var history = messages.map { ["role": $0.role, "content": $0.text] }
    if !instructions.isEmpty { history.insert(["role": "system", "content": instructions], at: 0) }
    var body: [String: Any] = [
      "model": model.id, "messages": history, "stream": true,
      "reasoning_effort": defaults.bool(forKey: "thinking") ? "high" : "none",
      "max_tokens": defaults.object(forKey: "maxTokens") as? Int ?? 32768,
    ]
    // Unless it was changed here, the service applies the model's own temperature.
    if let temperature = defaults.object(forKey: "temperature") as? Double { body["temperature"] = temperature }
    messages.append(Message(role: "assistant", text: ""))
    let answer = messages.count - 1
    replying = true
    reply = Task {
      await attempt {
        var request = URLRequest(url: Service.base.appendingPathComponent("inference/v1/chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        for try await line in bytes.lines {
          if code != 200 { throw ServiceError(message: "The model couldn't reply: \(line)") }
          guard line.hasPrefix("data: "), line != "data: [DONE]" else { continue }
          let chunk = J(try JSONSerialization.jsonObject(with: Data(line.dropFirst(6).utf8)))
          let delta = chunk["choices"].array.first?["delta"]["content"].string ?? ""
          if !delta.isEmpty && answer < messages.count { messages[answer].text += delta }
        }
      }
      if !Task.isCancelled { replying = false; try? await loadModels() }
    }
  }
}

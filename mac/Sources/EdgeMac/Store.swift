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

enum Screen: Equatable { case chat, models, connections, settings }

@MainActor
final class Store: ObservableObject {
  let service: Service
  let chat: ChatStore
  @Published var screen = Screen.chat
  @Published var status = "Starting Edge…"
  @Published var error: String?
  @Published var models: [Model] = []
  @Published var picks: [Pick] = []
  @Published var harnesses: [Harness] = []
  @Published var usedMemory = 0.0
  @Published var totalMemory = Double(ProcessInfo.processInfo.physicalMemory)
  @Published var processor = ""
  @Published var permissions = "full"
  @Published var toolCalls = 100
  @Published var instructions = ""
  // What is typed or opened on a screen. It lives here so it survives switching screens.
  @Published var explore = false
  @Published var modelSearch = ""
  @Published var openPick: String?
  @Published var removing: Model?
  @Published var agentSearch = ""
  @Published var copied: String?
  @Published var settingsSection = "Chat"
  private var ready = false

  init() {
    let service = Service()
    self.service = service
    chat = ChatStore(service: service)
  }

  var installed: [Model] { models.filter(\.installed) }
  var current: Model? { installed.first { $0.id == chat.model } ?? installed.first }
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
        if tick % (changing ? 1 : 4) == 0 {
          try await loadModels()
          try await chat.refresh()
        }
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
    try await chat.refresh()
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
      let state = try await service.call("WatchHarnessConnections")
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
}

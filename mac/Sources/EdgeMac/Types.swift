import Foundation

struct ChatSummary: Decodable, Identifiable, Hashable, Sendable {
    struct Times: Decodable, Hashable, Sendable { let created: Double; let updated: Double }
    let id: String
    let title: String
    let time: Times
    let messageCount: Int
    let running: Bool
}
struct ChatPage: Decodable { let chats: [ChatSummary]; let hasMore: Bool }

struct ResponseSettings: Codable, Equatable, Sendable {
    var systemPrompt = "You are a helpful assistant chatting inside Edge, an app that runs AI models on the user's hardware."
    var temperature: Double?
    var maxOutputTokens: Int?
    var topP: Double?
    var topK: Int?
    var minP: Double?
    var repetitionPenalty: Double?
    var presencePenalty: Double?
    var frequencyPenalty: Double?
    var seed: Int?
    var stop: [String] = []

    var json: [String: Any] {
        (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(self))) as? [String: Any] ?? [:]
    }
}
struct ModelDefaults: Decodable, Sendable { let reasoningEffort: String?; let settings: ResponseSettings }

struct ContentPart: Decodable, Equatable, Sendable {
    struct Span: Decodable, Equatable, Sendable { let started: Double; let ended: Double }
    let type: String  // "text" or "reasoning"
    var text: String
    var time: Span?
}
struct ResponseFailure: Decodable, Equatable, Sendable { let type: String; let message: String?; let code: String? }
struct ResponseOutcome: Decodable, Equatable, Sendable {
    let type: String
    let finishReason: String?
    let error: ResponseFailure?
    let by: String?
}
struct ResponseUsage: Decodable, Equatable, Sendable { let promptTokens: Int; let cachedTokens: Int; let completionTokens: Int }
struct ResponseTimings: Decodable, Equatable, Sendable { let promptMs: Double; let predictedMs: Double; let timeToFirstTokenMs: Double }
struct ResponseEnd: Decodable, Equatable, Sendable {
    let outcome: ResponseOutcome
    let usage: ResponseUsage?
    let timings: ResponseTimings?
}
struct Attachment: Decodable, Equatable, Sendable {
    struct Image: Decodable, Equatable, Sendable { let id: String; let name: String }
    let type: String
    let id: String?
    let name: String?
    let image: Image?
    var label: String { name ?? image?.name ?? "Attachment" }
    var storedId: String? { image?.id ?? id }
}
/// The passages of a folder's files a message was answered with.
struct MessageSources: Decodable, Equatable, Sendable {
    struct Locator: Decodable, Equatable, Sendable { let type: String; let start: Int?; let end: Int?; let page: Int? }
    struct Passage: Decodable, Equatable, Identifiable, Sendable {
        let number: Int
        let path: String
        let locator: Locator
        let text: String
        var id: Int { number }
    }
    let folder: String
    let passages: [Passage]
    let files: Int
    let skippedCount: Int
}
struct FactReport: Decodable, Sendable {
    struct Source: Decodable, Sendable { let title: String; let url: String }
    struct Claim: Decodable, Sendable { let claim: String; let verdict: String; let explanation: String; let source: Source? }
    let claims: [Claim]
}
struct AttachmentContent: Decodable { let mediaType: String; let data: String?; let text: String? }
struct PreviousResponse: Decodable, Equatable, Sendable { let id: String; let model: String; let content: [ContentPart] }
struct Message: Decodable, Equatable, Identifiable, Sendable {
    let type: String  // "user" or "assistant"
    let id: String
    let text: String?
    let attachments: [Attachment]?
    let model: String?
    let reasoningEffort: String?
    let settings: ResponseSettings?
    var content: [ContentPart]?
    let end: ResponseEnd?
    let previous: PreviousResponse?
    let sources: MessageSources?
}

struct LiveResponse: Decodable, Sendable {
    struct Phase: Decodable, Sendable {
        struct Kind: Decodable, Sendable { let type: String; let stage: String? }
        struct Progress: Decodable, Sendable { let completedTokens: Int?; let totalTokens: Int? }
        let phase: Kind
        let progress: Progress?
    }
    let id: String
    let phase: Phase?
    let pending: ContentPart?

    var status: String {
        switch phase?.phase.type {
        case "queued": return "Queued"
        case "model_loading": return "Loading model · \(phase?.phase.stage?.replacingOccurrences(of: "_", with: " ") ?? "")"
        case "prefill":
            if let done = phase?.progress?.completedTokens, let total = phase?.progress?.totalTokens, total > 0 {
                return "Reading prompt · \(done * 100 / total)%"
            }
            return "Reading prompt"
        case "generating": return "Writing"
        default: return "Preparing"
        }
    }
}

/// What a chat's watcher receives: a snapshot, then each settlement's changes.
struct ChatUpdate: Decodable, Sendable {
    struct Changed: Decodable, Sendable { let index: Int; let message: Message }
    let type: String
    let chat: ChatSummary?
    var snapshot: [Message] = []
    var changes: [Changed] = []
    /// `nil` when unchanged, `.some(nil)` when no response is running.
    let live: LiveResponse??

    enum Keys: String, CodingKey { case type, chat, messages, live }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        type = try values.decode(String.self, forKey: .type)
        chat = try values.decodeIfPresent(ChatSummary.self, forKey: .chat)
        if type == "snapshot" { snapshot = try values.decode([Message].self, forKey: .messages) }
        if type == "changed" { changes = try values.decode([Changed].self, forKey: .messages) }
        live = values.contains(.live) ? .some(try values.decode(LiveResponse?.self, forKey: .live)) : nil
    }
}

struct ServableModels: Decodable {
    struct Model: Decodable, Identifiable, Hashable {
        struct Reasoning: Decodable, Hashable { let default_effort: String?; let supported_efforts: [String]? }
        struct Architecture: Decodable, Hashable { let input_modalities: [String] }
        let id: String
        let name: String
        let context_length: Int?
        let reasoning: Reasoning?
        let architecture: Architecture?
        var vision: Bool { architecture?.input_modalities.contains("image") == true }
    }
    let data: [Model]
}

struct LocalModel: Decodable, Identifiable {
    struct Developer: Decodable { let name: String; let country: String? }
    struct Presentation: Decodable { let displayName: String; let variantLabel: String?; let description: String?; let developer: Developer? }
    struct Progress: Decodable { let stage: String?; let completedBytes: Double?; let totalBytes: Double?; let completed: Int?; let total: Int? }
    struct Failure: Decodable { let message: String? }
    struct Residency: Decodable { let _tag: String; let stage: String?; let fraction: Double?; let failure: Failure? }
    struct Installation: Decodable { let primaryPath: String? }
    struct Acquisition: Decodable { let _tag: String; let progress: Progress?; let residencyState: Residency?; let installation: Installation?; let failure: Tagged? }
    struct Tagged: Decodable { let _tag: String; let message: String?; let requiredBytes: Double?; let availableBytes: Double? }
    struct Serving: Decodable { let assessment: Assessment? }
    let modelId: String
    let presentation: Presentation
    let acquisitionState: Acquisition
    let servingState: Serving
    let storageBytes: Double
    var id: String { modelId }

    /// The model's files are on this Mac and it can be loaded, whatever else is happening to it.
    var usable: Bool {
        ["Installed", "External", "UpdateAvailable", "Updating", "UpdateFailed", "Optimizing", "OptimizationPending", "RemoveFailed"]
            .contains(acquisitionState._tag)
    }

    /// Why the last download, update, removal or load failed, in words for the person.
    var failureText: String? {
        if acquisitionState.residencyState?._tag == "Failed" {
            return acquisitionState.residencyState?.failure?.message ?? "The model couldn't be loaded."
        }
        if acquisitionState._tag == "RemoveFailed" { return acquisitionState.failure?.message ?? "The model couldn't be removed." }
        if acquisitionState._tag == "Unavailable" { return acquisitionState.failure?.message ?? "Edge can't read this model's files." }
        guard ["InstallFailed", "UpdateFailed"].contains(acquisitionState._tag), let failure = acquisitionState.failure else { return nil }
        switch failure._tag {
        case "Interrupted": return "The download was interrupted. Retry to continue."
        case "InsufficientDiskSpace":
            let short = max(0, (failure.requiredBytes ?? 0) - (failure.availableBytes ?? 0))
            return "Not enough disk space. Free at least \(formatBytes(short)) and retry."
        case "SourceUnavailable": return "This model is not available from its source."
        case "HuggingFaceAccessRequired": return "Hugging Face restricts this model. Sign in under Settings, request access on its page, then retry."
        case "NetworkUnavailable": return "Couldn't reach Hugging Face. Check your connection and retry."
        case "ProxyAuthenticationRequired": return "Your proxy asked for a password. Check the system proxy settings and retry."
        case "CorruptDownload": return "The downloaded file failed its check. Retry the download."
        case "LocalStorageFailure": return "Edge couldn't write the model to disk. Check disk access and retry."
        default: return failure.message ?? "The download failed (\(failure._tag))."
        }
    }
}
/// The engine's verdict on a model version for this Mac: what it takes and how fast it should run.
struct Assessment: Decodable {
    struct Memory: Decodable {
        struct Breakdown: Decodable { let weightsBytes: Double; let contextBytes: Double; let overheadBytes: Double }
        let totalRequiredBytes: Double?
        let breakdown: Breakdown?
    }
    struct Residency: Decodable {
        struct Performance: Decodable {
            struct Sample: Decodable { let contextTokens: Double; let estimatedTokensPerSecond: Double }
            let samples: [Sample]?
        }
        let performance: Performance?
    }
    struct Served: Decodable { let contextLength: Int? }
    struct Placement: Decodable { let deviceBytes: Double; let hostBytes: Double; let diskBytes: Double; let lookupDiskBytes: Double? }
    let _tag: String
    let memory: Memory?
    let residency: Residency?
    let served: Served?
    let placement: Placement?
    /// Only on a version that doesn't fit: what it would need, and how far short this Mac is.
    let totalRequiredBytes: Double?
    let deficitBytes: Double?
    /// Only on a version the engine can't run: every feature of its files it lacks.
    struct Reason: Decodable { let _tag: String }
    let reasons: [Reason]?

    /// Why the engine can't run this version, so that it doesn't read as a lack of memory.
    var refusal: String? {
        reasons?.first.map {
            switch $0._tag {
            case "WeightTypes": "weight format not supported"
            case "Architecture": "architecture not supported"
            case "Tokenizer", "ChatTemplate": "tokenizer not supported"
            default: "model feature not supported"
            }
        }
    }

    /// Memory the version takes while loaded: weights kept in memory, context and overhead.
    var memoryBytes: Double? { memory?.totalRequiredBytes ?? totalRequiredBytes }
    /// What it reads from the SSD while running instead of holding in memory.
    var diskBytes: Double? { placement.map { $0.diskBytes + ($0.lookupDiskBytes ?? 0) } }

    var wordsPerSecond: Int? { residency?.performance?.samples?.first.map { Int(($0.estimatedTokensPerSecond * 0.75).rounded()) } }
}

struct SearchResults: Decodable {
    struct Result: Decodable, Identifiable {
        let repository: String
        let displayName: String
        let uploader: String
        let downloads: Int
        let gated: Bool
        var id: String { repository }
    }
    let results: [Result]
    let nextCursor: String?
}

struct Inspection: Decodable {
    struct Source: Decodable { let _tag: String; let repository: String?; let commit: String? }
    struct Version: Decodable, Identifiable {
        let label: String
        let files: [String]
        let downloadBytes: Double
        let assessment: Assessment?
        let recommended: Bool
        var id: String { label }
    }
    struct Reason: Decodable {}
    let source: Source
    let displayName: String
    let license: String?
    let versions: [Version]
    let unsupportedArchitecture: [Reason]?
}

struct ContextRungs: Decodable {
    struct Rung: Decodable, Identifiable {
        let tokens: Int
        let fits: Bool
        let memoryBytes: Double
        let shortfallBytes: Double?
        let placement: Assessment.Placement?
        var id: Int { tokens }
    }
    let rungs: [Rung]
}

struct Catalog: Decodable {
    struct Entry: Decodable { let product: LocalModel }
    let _tag: String
    let models: [Entry]?
}

struct Hardware: Decodable {
    struct Accelerator: Decodable {
        struct Executor: Decodable { let deviceId: String; let backend: String }
        let acceleratorId: String
        let name: String
        let executors: [Executor]
    }
    let productName: String?
    let processor: String?
    let totalSystemMemoryBytes: Double?
    let unifiedGpuCapacityBytes: Double?
    let accelerators: [Accelerator]?
}
struct GpuDevices: Decodable { let mode: String; let deviceIds: [String] }
struct MemoryLimits: Decodable {
    struct Limit: Decodable { let maxBytes: Double?; let reserveBytes: Double? }
    let host: Limit?
    let vram: Limit?
}
struct ModelLocations: Decodable {
    struct Location: Decodable, Identifiable {
        struct Folder: Decodable { let path: String; let state: String }
        let kind: String
        let paths: [Folder]
        let enabled: Bool
        let automatic: Bool
        let state: String
        var id: String { automatic ? kind : paths.first?.path ?? kind }
    }
    let locations: [Location]
}
struct BrowserSignIn: Decodable { let authorizationUrl: String }
struct HarnessSetup: Decodable { let prompt: String; let runCommand: String; let docsUrl: String }
struct HarnessSnapshot: Decodable, Sendable {
    struct Harness: Decodable, Identifiable, Sendable {
        struct Inspection: Decodable, Sendable { let _tag: String; let reason: String? }
        let id: String
        let name: String
        let installed: Bool
        let inspection: Inspection
    }
    let _tag: String
    let connections: [Harness]?
    let message: String?
}
struct IdleTimeout: Codable { let minutes: Int? }
struct NetworkAccess: Decodable {
    struct Interface: Decodable { let name: String; let address: String; let kind: String }
    let enabled: Bool
    let requireApiKey: Bool
    let remoteApp: Bool
    let apiKey: String?
    let bind: String?
    let port: Int
    let interfaces: [Interface]
    let reachableAddresses: [String]
    let pending: Bool
    let warning: String?
}
struct ModelStorage: Decodable { let path: String; let source: String; let defaultPath: String; let warning: String? }
struct HuggingFaceAccount: Decodable { let _tag: String; let username: String? }
struct Usage: Decodable {
    struct Day: Decodable { let date: String; let totalTokens: Int }
    struct Model: Decodable { let id: String; let requests: Int }
    let dailyActivity: [Day]?
    let models: [Model]?
    let _tag: String
    let message: String?
    let requests: Int?
    let inputTokens: Int?
    let cachedInputTokens: Int?
    let outputTokens: Int?
    let totalTokens: Int?
    let tokensPerSecond: Double?
    let timeToFirstTokenMs: Double?
}

func newIdentifier() -> String {
    let letters = "abcdefghijklmnopqrstuvwxyz", all = letters + "0123456789"
    return String(letters.randomElement()!) + String((0..<11).map { _ in all.randomElement()! })
}

func formatBytes(_ bytes: Double) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }

import IOKit.ps

func onBattery() -> Bool {
    let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
    return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue
}

/// How a model version fits this Mac, by the Electron app's rule: streaming from host or disk, or taking
/// more than 60% of unified memory, is a tight fit.
enum Fit {
    case smooth, tight, tooBig, unsupported

    init(_ assessment: Assessment, unifiedBytes: Double?) {
        switch assessment._tag {
        case "Fits":
            let placement = assessment.placement
            let streams = (placement?.hostBytes ?? 0) > 0 || (placement?.diskBytes ?? 0) > 0
            let heavy = unifiedBytes.map { $0 > 0 && (placement?.deviceBytes ?? 0) / $0 > 0.6 } ?? false
            self = streams || heavy ? .tight : .smooth
        case "DoesNotFit": self = .tooBig
        default: self = .unsupported
        }
    }

    var label: String {
        switch self {
        case .smooth: "Runs smoothly"
        case .tight: "Tight fit"
        case .tooBig: "Too big"
        case .unsupported: "Can't run"
        }
    }
}

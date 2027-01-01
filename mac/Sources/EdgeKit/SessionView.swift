import Foundation

// What the service says about one conversation: `packages/acn-protocol/src/schemas/transcript.ts`.
// Unions are tagged by `type` (output parts by `_tag`), absent keys mean no value, times are epoch milliseconds.

public enum Mode: String, Codable, Sendable { case full, readOnly = "read_only" }

private enum TagKey: String, CodingKey { case type }
private func tag(of decoder: Decoder) throws -> String {
  try decoder.container(keyedBy: TagKey.self).decode(String.self, forKey: .type)
}
private func unknown(_ tag: String, _ decoder: Decoder) -> DecodingError {
  .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown type \(tag)"))
}

public struct TimeSpan: Decodable, Equatable, Sendable {
  public let started: Double, ended: Double
  public init(started: Double, ended: Double) { (self.started, self.ended) = (started, ended) }
}

public struct SessionView: Decodable, Sendable {
  public struct Config: Decodable, Sendable { public let model: String?, reasoningEffort: String?, mode: Mode, cwd: String? }
  public struct Times: Decodable, Equatable, Sendable { public let created: Double, updated: Double }
  public struct Summary: Decodable, Sendable {
    public let id: String, title: String, cwd: String, time: Times, messageCount: Int, running: Bool
  }
  public struct Context: Decodable, Sendable { public let used: Int, limit: Int? }
  public struct Transcript: Decodable, Sendable { public internal(set) var entries: [Entry]; public let pending: [Pending] }

  public let config: Config
  public let session: Summary
  public let activeTurnId: String?
  public let model: String?
  public let context: Context
  public internal(set) var transcript: Transcript
  public let live: Live
}

public struct Pending: Decodable, Identifiable, Sendable { public let id: String, time: Double, parts: [Part] }

/// A part of a user message.
public enum Part: Decodable, Equatable, Sendable {
  case text(String), file(name: String), fileMention(path: String), directoryMention(path: String), skill(name: String)

  private enum Keys: String, CodingKey { case text, file, path, name }
  public init(from decoder: Decoder) throws {
    let object = try decoder.container(keyedBy: Keys.self)
    switch try tag(of: decoder) {
    case "text": self = .text(try object.decode(String.self, forKey: .text))
    case "file":
      let file = try object.decode(StoredFile.self, forKey: .file)
      self = .file(name: file.name ?? (file.mediaType.hasPrefix("image/") ? "image" : file.id))
    case "file_mention": self = .fileMention(path: try object.decode(String.self, forKey: .path))
    case "directory_mention": self = .directoryMention(path: try object.decode(String.self, forKey: .path))
    case "skill": self = .skill(name: try object.decode(String.self, forKey: .name))
    case let other: throw unknown(other, decoder)
    }
  }
}

public struct StoredFile: Decodable, Equatable, Sendable { public let id: String, mediaType: String, name: String? }

/// A piece of what a tool returned.
public enum Content: Decodable, Equatable, Sendable {
  case text(String, saved: StoredFile?), file(StoredFile)

  private enum Keys: String, CodingKey { case text, saved, file }
  public init(from decoder: Decoder) throws {
    let object = try decoder.container(keyedBy: Keys.self)
    switch try tag(of: decoder) {
    case "text": self = .text(try object.decode(String.self, forKey: .text), saved: try object.decodeIfPresent(StoredFile.self, forKey: .saved))
    case "file": self = .file(try object.decode(StoredFile.self, forKey: .file))
    case let other: throw unknown(other, decoder)
    }
  }
}

public struct FileRead: Decodable, Equatable, Sendable { public let path: String, kind: String }
public struct FileChange: Decodable, Equatable, Sendable {
  public let path: String, type: String, lines: Int?, before: String?, after: String?
}
public struct Search: Decodable, Equatable, Sendable { public let path: String?, matches: Int, files: Int?, truncated: Bool }
public struct Command: Decodable, Equatable, Sendable {
  public let exitCode: Int?, signal: String?, durationMs: Double, timedOut: Bool, timeoutMs: Double?
}

public enum ToolDetails: Decodable, Equatable, Sendable {
  case fileRead(FileRead), fileChange([FileChange]), search(Search), command(Command)

  private enum Keys: String, CodingKey { case changes }
  public init(from decoder: Decoder) throws {
    switch try tag(of: decoder) {
    case "file_read": self = .fileRead(try FileRead(from: decoder))
    case "file_change": self = .fileChange(try decoder.container(keyedBy: Keys.self).decode([FileChange].self, forKey: .changes))
    case "search": self = .search(try Search(from: decoder))
    case "command": self = .command(try Command(from: decoder))
    case let other: throw unknown(other, decoder)
    }
  }
}

public enum Outcome: Decodable, Equatable, Sendable {
  case completed([Content], ToolDetails?), failed(String, [Content]?, ToolDetails?), interrupted([Content]?, ToolDetails?)

  public var details: ToolDetails? {
    switch self {
    case .completed(_, let details), .failed(_, _, let details), .interrupted(_, let details): details
    }
  }
  private enum Keys: String, CodingKey { case content, details, message }
  public init(from decoder: Decoder) throws {
    let object = try decoder.container(keyedBy: Keys.self)
    let details = try object.decodeIfPresent(ToolDetails.self, forKey: .details)
    let content = try object.decodeIfPresent([Content].self, forKey: .content)
    switch try tag(of: decoder) {
    case "completed": self = .completed(content ?? [], details)
    case "failed": self = .failed(try object.decode(String.self, forKey: .message), content, details)
    case "interrupted": self = .interrupted(content, details)
    case let other: throw unknown(other, decoder)
    }
  }
}

public struct ToolCall: Decodable, Identifiable, Equatable, Sendable {
  public struct End: Decodable, Equatable, Sendable { public let time: Double, outcome: Outcome }
  public let id: String, name: String, input: String, started: Double?, end: End?
  public init(id: String, name: String, input: String, started: Double? = nil, end: End? = nil) {
    (self.id, self.name, self.input, self.started, self.end) = (id, name, input, started, end)
  }
}

public struct ModelFailure: Decodable, Equatable, Sendable { public let type: String, message: String }
public struct Usage: Decodable, Equatable, Sendable { public let inputTokens: Int, outputTokens: Int, cachedTokens: Int? }
public struct Timings: Decodable, Equatable, Sendable { public let prefillMs: Double?, decodeMs: Double? }

public struct OutputPart: Decodable, Equatable, Sendable {
  public enum Kind: String, Decodable, Sendable { case text, reasoning }
  public let kind: Kind, text: String, time: TimeSpan
  private enum CodingKeys: String, CodingKey { case kind = "_tag", text, time }
  public init(kind: Kind, text: String, time: TimeSpan) { (self.kind, self.text, self.time) = (kind, text, time) }
}

public enum StepOutcome: Decodable, Equatable, Sendable {
  case completed, failed(ModelFailure), interrupted, steered
  private enum Keys: String, CodingKey { case failure }
  public init(from decoder: Decoder) throws {
    switch try tag(of: decoder) {
    case "completed": self = .completed
    case "failed": self = .failed(try decoder.container(keyedBy: Keys.self).decode(ModelFailure.self, forKey: .failure))
    case "interrupted": self = .interrupted
    case "steered": self = .steered
    case let other: throw unknown(other, decoder)
    }
  }
}

public struct UserEntry: Decodable, Sendable { public let id: String, time: Double, parts: [Part] }
public struct StepEntry: Decodable, Sendable {
  public struct End: Decodable, Sendable { public let time: Double, outcome: StepOutcome, usage: Usage?, timings: Timings? }
  public let id: String, turnId: String, model: String, started: Double, parts: [OutputPart], toolCalls: [ToolCall], end: End?
}
public struct CompactionEntry: Decodable, Sendable {
  public struct End: Decodable, Sendable {
    public struct Result: Decodable, Sendable { public let type: String }
    public let time: Double, outcome: Result
  }
  public let id: String, started: Double, end: End?
}
public struct ModelSwitched: Decodable, Sendable { public let time: Double, model: String }
public struct Notice: Decodable, Sendable { public let time: Double, turnId: String, kind: String, toolCallLimit: Int? }

public enum Entry: Decodable, Sendable {
  case user(UserEntry), step(StepEntry), compaction(CompactionEntry), modelSwitched(ModelSwitched), notice(Notice)

  public init(from decoder: Decoder) throws {
    switch try tag(of: decoder) {
    case "user": self = .user(try UserEntry(from: decoder))
    case "step": self = .step(try StepEntry(from: decoder))
    case "compaction": self = .compaction(try CompactionEntry(from: decoder))
    case "model_switched": self = .modelSwitched(try ModelSwitched(from: decoder))
    case "notice": self = .notice(try Notice(from: decoder))
    case let other: throw unknown(other, decoder)
    }
  }
}

/// What is happening now.
public struct Live: Decodable, Sendable {
  public struct Phase: Decodable, Sendable {
    public struct Name: Decodable, Sendable { public let type: String, stage: String? }
    public struct Progress: Decodable, Sendable { public let type: String, completedTokens: Int?, totalTokens: Int?, cachedTokens: Int?, details: JSON? }
    public let phase: Name, progress: Progress?
  }
  public struct ToolInput: Decodable, Sendable { public let name: String, chunks: [String] }
  public struct ToolOutput: Decodable, Sendable { public let callId: String, tail: String }

  public let stepId: String?, phase: Phase?
  public let text: [String], reasoning: [String]
  public let reasoningStarted: Double?
  public let toolInput: ToolInput?, toolOutput: ToolOutput?
  public let retryAt: Double?
  public let compacting: Bool
}

public enum WatchEvent: Decodable, Sendable {
  case state(JSON), patch([PatchOp]), removed

  private enum Keys: String, CodingKey { case view, ops }
  public init(from decoder: Decoder) throws {
    let object = try decoder.container(keyedBy: Keys.self)
    switch try tag(of: decoder) {
    case "state": self = .state(try object.decode(JSON.self, forKey: .view))
    case "patch": self = .patch(try object.decode([PatchOp].self, forKey: .ops))
    case "removed": self = .removed
    case let other: throw unknown(other, decoder)
    }
  }
}

/// This app's copy of a watched conversation. Entries already read are kept, so an update reads only
/// what it changed, however long the conversation is.
public struct SessionMirror: Sendable {
  private var tree: JSON?
  /// One place per entry in the tree; empty until it is read, and again once a patch touches it.
  private var entries: [Entry?] = []
  public init() {}

  /// The view after `event`, or none once the conversation is removed.
  public mutating func receive(_ event: WatchEvent) throws -> SessionView? {
    switch event {
    case .state(let view):
      tree = view
      forget()
    case .patch(let ops):
      guard tree != nil else { throw PatchError(message: "a patch before the state") }
      for op in ops {
        try apply([op], to: &tree!)
        touched(op)
      }
    case .removed:
      tree = nil
      forget()
    }
    return try tree.map { try read($0) }
  }

  private var stored: [JSON] {
    if case .array(let entries)? = tree?["transcript"]?["entries"] { return entries }
    return []
  }

  private mutating func forget() { entries = Array(repeating: nil, count: stored.count) }

  private mutating func touched(_ op: PatchOp) {
    let path: [PathKey], inserted: Bool, removed: Bool
    switch op {
    case .add(let at, _): (path, inserted, removed) = (at, true, false)
    case .replace(let at, _): (path, inserted, removed) = (at, false, false)
    case .remove(let at): (path, inserted, removed) = (at, false, true)
    case .move: return forget()
    }
    // The whole list, or something holding it, changed.
    if path.isEmpty || (path[0] == .key("transcript") && (path.count == 1 || (path.count == 2 && path[1] == .key("entries")))) {
      return forget()
    }
    guard path.count > 2, path[0] == .key("transcript"), path[1] == .key("entries"), case .index(let index) = path[2] else { return }
    if path.count == 3 && inserted { entries.insert(nil, at: index) }
    else if path.count == 3 && removed { entries.remove(at: index) }
    else if index == entries.count { entries.append(nil) }
    else { entries[index] = nil }
  }

  private mutating func read(_ tree: JSON) throws -> SessionView {
    func decode<T: Decodable>(_ type: T.Type, _ value: JSON) throws -> T {
      try JSONDecoder().decode(type, from: JSONEncoder().encode(value))
    }
    var rest = tree
    if case .object(var view) = tree, case .object(var transcript)? = view["transcript"] {
      transcript["entries"] = .array([])
      view["transcript"] = .object(transcript)
      rest = .object(view)
    }
    var view = try decode(SessionView.self, rest)
    let stored = stored
    for index in entries.indices where entries[index] == nil { entries[index] = try decode(Entry.self, stored[index]) }
    view.transcript.entries = entries.map { $0! }
    return view
  }
}

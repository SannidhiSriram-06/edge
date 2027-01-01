import Foundation

public func newID() -> String {
  let letters = "abcdefghijklmnopqrstuvwxyz"
  return String(letters.randomElement()!) + String((0..<11).map { _ in (letters + "0123456789").randomElement()! })
}

/// `SendMessage`. Of a model's saved settings, chat sends only those the engine doesn't apply itself.
public func sendPayload(session: String, message: String, text: String, mode: Mode, cwd: String, model: String,
  reasoningEffort: String?, saved: JSON?) -> [String: Any] {
  var settings: [String: Any] = ["stop": [String]()]
  for key in ["maxOutputTokens", "seed", "stop"] {
    if let value = saved?["settings"]?[key] { settings[key] = value.foundation }
  }
  var payload: [String: Any] = ["sessionId": session, "messageId": message, "text": text, "uploads": [Any](),
    "savedBlobs": [Any](), "mentions": [Any](), "mode": mode.rawValue, "cwd": cwd, "model": model, "settings": settings]
  if let reasoningEffort { payload["reasoningEffort"] = reasoningEffort }
  return payload
}

/// The reasoning level to ask for: the selection when the model offers it, else the fallback, else its first.
public func effort(offered: [String], mandatory: Bool, selected: String?, fallback: String?) -> String? {
  let levels = offered.filter { !mandatory || ($0 != "none" && $0 != "off") }
  return [selected, fallback].compactMap { $0 }.first(where: levels.contains) ?? levels.first
}

/// A message's words as they would be typed.
public func composed(_ parts: [Part]) -> String {
  parts.map { part in
    switch part {
    case .text(let text): text
    case .fileMention(let path), .directoryMention(let path): "@\(path)"
    case .skill(let name): "$\(name)"
    case .file: ""
    }
  }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Withdrawn messages go back into the composer, ahead of what has been typed since.
public func restored(_ messages: [[Part]], before typed: String) -> String {
  (messages.map(composed) + [typed]).filter { !$0.isEmpty }.joined(separator: "\n\n")
}

/// A saved conversation in the list.
public struct Recent: Decodable, Identifiable, Equatable, Sendable {
  public let id: String, title: String, cwd: String, running: Bool, time: SessionView.Times
}

public struct RecentFolder: Identifiable, Sendable {
  public let folder: String, label: String, sessions: [Recent]
  public var id: String { folder }
}

/// Chats under their folders, the folder and chat last used first.
public func grouped(_ sessions: [Recent], home: String) -> [RecentFolder] {
  func trimmed(_ path: String) -> String { path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path }
  var order: [String] = [], folders: [String: [Recent]] = [:]
  for session in sessions.sorted(by: { $0.time.updated > $1.time.updated }) {
    let folder = trimmed(session.cwd)
    if folders[folder] == nil { order.append(folder) }
    folders[folder, default: []].append(session)
  }
  return order.map { RecentFolder(folder: $0, label: $0 == trimmed(home) ? "Home" : baseName($0), sessions: folders[$0]!) }
}

/// A model's saved defaults with its reasoning level and output limit changed, and everything else kept.
/// `sampling` is what is in force now: saving defaults replaces the model's sampling with theirs.
public func modelDefaults(_ current: JSON?, sampling: JSON, reasoningEffort: String?, maxOutputTokens: Int?) -> JSON {
  var settings: [String: JSON] = ["stop": .array([])]
  if case .object(let saved)? = current?["settings"] { settings = saved }
  var now: [String: JSON] = [:]
  if case .object(let values) = sampling { now = values }
  for key in ["temperature", "topP", "topK", "minP", "repetitionPenalty", "presencePenalty", "frequencyPenalty"] { settings[key] = now[key] }
  settings["maxOutputTokens"] = maxOutputTokens.map { .number(Double($0)) }
  var defaults: [String: JSON] = ["settings": .object(settings)]
  defaults["reasoningEffort"] = reasoningEffort.map(JSON.string)
  return .object(defaults)
}

/// A model's sampling with its temperature changed; none leaves the model's own.
public func withTemperature(_ sampling: JSON, _ temperature: Double?) -> JSON {
  var values: [String: JSON] = [:]
  if case .object(let current) = sampling { values = current }
  values["temperature"] = temperature.map(JSON.number)
  return .object(values)
}

/// What is typed but not sent, one for each conversation and one for a new chat.
public struct Drafts: Sendable {
  private var texts: [String: String] = [:]
  public init() {}

  public subscript(chat: String?) -> String {
    get { texts[chat ?? ""] ?? "" }
    set { texts[chat ?? ""] = newValue.isEmpty ? nil : newValue }
  }

  public mutating func restore(_ messages: [[Part]], into chat: String?) {
    self[chat] = restored(messages, before: self[chat])
  }
}

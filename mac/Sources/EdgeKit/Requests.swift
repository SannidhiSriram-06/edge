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

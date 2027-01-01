import Foundation

/// A reply cut into blocks. Inline styles stay in the text.
public enum Block: Equatable, Sendable {
  case paragraph(String), heading(Int, String), item(depth: Int, marker: String, text: String)
  case quote(String), code(language: String, text: String), table(String), rule
}

public func blocks(_ markdown: String) -> [Block] {
  var out: [Block] = [], paragraph: [String] = []
  /// A fence still open: its marks, language and lines.
  var fence: (mark: String, language: String, lines: [String])?
  func flush() {
    if !paragraph.isEmpty { out.append(.paragraph(paragraph.joined(separator: "\n"))); paragraph = [] }
  }
  // A small model sometimes writes the tags around its reasoning into the reply.
  let clean = markdown.replacingOccurrences(of: "<think>", with: "").replacingOccurrences(of: "</think>", with: "")
  for line in clean.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    if let open = fence {
      if trimmed.hasPrefix(open.mark) && trimmed.allSatisfy({ $0 == open.mark.first }) {
        out.append(.code(language: open.language, text: open.lines.joined(separator: "\n")))
        fence = nil
      } else {
        fence!.lines.append(line)
      }
    } else if trimmed.hasPrefix("~~~") || (trimmed.hasPrefix("```") && !trimmed.drop { $0 == "`" }.contains("`")) {
      flush()
      let mark = String(trimmed.prefix { $0 == trimmed.first })
      fence = (mark, trimmed.dropFirst(mark.count).trimmingCharacters(in: .whitespaces), [])
    } else if trimmed.isEmpty {
      flush()
    } else if let heading = trimmed.firstMatch(of: #/^(#{1,6})\s+(.*)$/#) {
      flush()
      out.append(.heading(heading.1.count, String(heading.2)))
    } else if trimmed.count >= 3 && ["-", "*", "_"].contains(where: { mark in trimmed.allSatisfy { String($0) == mark } }) {
      flush()
      out.append(.rule)
    } else if let item = line.firstMatch(of: #/^(\s*)([-*+]|\d+[.)])\s+(.*)$/#) {
      flush()
      let marker = String(item.2)
      out.append(.item(depth: item.1.count / 2, marker: marker.first!.isNumber ? marker : "•", text: String(item.3)))
    } else if trimmed.hasPrefix(">") {
      flush()
      let said = String(trimmed.dropFirst().drop { $0 == " " })
      if case .quote(let before) = out.last { out[out.count - 1] = .quote(before + "\n" + said) } else { out.append(.quote(said)) }
    } else if trimmed.hasPrefix("|") {
      flush()
      if case .table(let before) = out.last { out[out.count - 1] = .table(before + "\n" + trimmed) } else { out.append(.table(trimmed)) }
    } else {
      paragraph.append(trimmed)
    }
  }
  flush()
  // While a reply streams, its last fence has no end yet.
  if let open = fence { out.append(.code(language: open.language, text: open.lines.joined(separator: "\n"))) }
  return out
}

import Foundation
import Testing
@testable import EdgeKit

private struct Bytes: AsyncSequence, Sendable {
  typealias Element = UInt8
  let bytes: [UInt8]
  struct AsyncIterator: AsyncIteratorProtocol {
    var rest: ArraySlice<UInt8>
    mutating func next() async -> UInt8? { rest.popFirst() }
  }
  func makeAsyncIterator() -> AsyncIterator { AsyncIterator(rest: bytes[...]) }
}

private struct NotYet: Error {}

private actor Attempts {
  var made = 0
  func next() throws -> AsyncThrowingStream<String, Error> {
    made += 1
    if made < 3 { throw NotYet() }
    return AsyncThrowingStream { stream in
      stream.yield(#"{"_tag":"Chunk","values":[{"_tag":"payload","payload":1}]}"#)
      stream.yield(#"{"_tag":"Exit","exit":{"_tag":"Failure","cause":{"error":{"_tag":"Done"}}}}"#)
      stream.finish()
    }
  }
}

struct ReviewTests {
  @Test func splitsLinesOnNewlinesOnly() async throws {
    let text = "{\"a\":\"x\u{2028}y\u{2029}z\u{85}\"}\n{\"b\":1}\n"
    var seen: [String] = []
    for try await line in lines(of: Bytes(bytes: Array(text.utf8))) { seen.append(line) }
    #expect(seen == ["{\"a\":\"x\u{2028}y\u{2029}z\u{85}\"}", "{\"b\":1}"])
  }

  @Test(arguments: [
    (#"cut \ud83d"#, "cut \u{FFFD}"),
    (#"\ude00 cut"#, "\u{FFFD} cut"),
    (#"\ud83d\ude00"#, "😀"),
    (#"\\ud83d"#, #"\ud83d"#),
  ]) func readsTextCutThroughAnEmoji(_ sent: String, _ read: String) throws {
    let line = #"{"_tag":"Chunk","values":[{"_tag":"payload","payload":"\#(sent)"}]}"#
    #expect(try frames(line) == [.value(.string(read))])
  }

  @Test func keepsTryingWhileTheServiceStarts() async {
    let attempts = Attempts()
    var seen: [JSON] = []
    do {
      for try await value in subscribe(retry: .milliseconds(1), open: { try await attempts.next() }) { seen.append(value) }
    } catch {}
    #expect(seen == [.number(1)])
  }

  @Test func updatesALongConversationWithoutReadingItAllAgain() throws {
    var mirror = SessionMirror()
    var tree = JSON.null
    for event in try events("turn") {
      if case .state(let view) = event { tree = view }
      if case .patch(let ops) = event { try apply(ops, to: &tree) }
    }
    guard case .object(var view) = tree, case .object(var transcript)? = view["transcript"],
      case .array(let entries)? = transcript["entries"] else { Issue.record("no entries"); return }
    transcript["entries"] = .array((0..<100).flatMap { _ in entries })
    view["transcript"] = .object(transcript)
    _ = try mirror.receive(.state(.object(view)))
    let change = ops(#"[{"op":"replace","path":["transcript","entries",3,"started"],"value":1}]"#)
    let took = try ContinuousClock().measure { _ = try mirror.receive(.patch(change)) }
    #expect(took < .milliseconds(8))
  }

  /// What the mirror keeps must read the same as reading the whole tree.
  @Test(arguments: ["turn", "readonly", "stopped"]) func keepsEveryEntryCurrent(_ name: String) throws {
    var mirror = SessionMirror()
    var tree = JSON.null
    func check(_ event: WatchEvent) throws {
      let kept = try mirror.receive(event)!
      let whole = try JSONDecoder().decode(SessionView.self, from: JSONEncoder().encode(tree))
      #expect(String(describing: kept.transcript.entries) == String(describing: whole.transcript.entries))
    }
    for event in try events(name) {
      if case .state(let view) = event { tree = view }
      if case .patch(let ops) = event { try apply(ops, to: &tree) }
      try check(event)
    }
    for change in [
      #"[{"op":"add","path":["transcript","entries",0],"value":{"type":"model_switched","time":1,"model":"z"}}]"#,
      #"[{"op":"remove","path":["transcript","entries",1]}]"#,
      #"[{"op":"replace","path":["transcript","entries",0],"value":{"type":"model_switched","time":2,"model":"y"}}]"#,
      #"[{"op":"replace","path":["transcript","entries"],"value":[]}]"#,
    ] {
      try apply(ops(change), to: &tree)
      try check(.patch(ops(change)))
    }
  }

  @Test func cleansTerminalLinksQuickly() {
    let text = String(repeating: "\u{1B}]8;;http://x\u{1B}\\link\u{1B}]8;;\u{1B}\\\n", count: 1000) + "\u{1B}]0;t\u{7}end"
    var shown = ""
    let took = ContinuousClock().measure { shown = shownOutput(text) }
    #expect(shown.hasPrefix("link\nlink\n") && shown.hasSuffix("link\nend"))
    #expect(took < .milliseconds(200))
  }

  @Test func doesNotCompareTheSameEditAgain() {
    let old = (0..<1500).map { "line \($0)" }.joined(separator: "\\n")
    let call = ToolCall(id: "big", name: "edit", input: #"{"path":"a","oldString":"\#(old)","newString":"\#(old)\nmore"}"#, started: 0,
      end: try! JSONDecoder().decode(ToolCall.End.self, from: Data(#"{"time":1,"outcome":{"type":"completed","content":[],"details":{"type":"file_change","changes":[{"path":"a","type":"edit"}]}}}"#.utf8)))
    let first = toolLine(call).target
    let took = ContinuousClock().measure { for _ in 0..<50 { _ = toolLine(call) } }
    #expect(first == "a +1 −0" && toolLine(call).target == first)
    #expect(took < .milliseconds(100))
  }

  @Test func keepsADraftForEachChat() {
    var drafts = Drafts()
    drafts["a"] = "for a"
    #expect(drafts["b"] == "" && drafts[nil] == "")
    drafts.restore([[.text("queued")]], into: "a")
    #expect(drafts["a"] == "queued\n\nfor a")
    drafts.restore([[.text("new")]], into: nil)
    #expect(drafts[nil] == "new" && drafts["b"] == "")
  }
}

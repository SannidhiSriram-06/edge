import Foundation
import Testing
@testable import EdgeKit

func events(_ name: String) throws -> [WatchEvent] {
  let url = Bundle.module.url(forResource: name, withExtension: "ndjson", subdirectory: "Fixtures")!
  return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map {
    try JSONDecoder().decode(WatchEvent.self, from: Data($0.utf8))
  }
}

/// The view after every event of a recording.
func replay(_ name: String) throws -> SessionView {
  var mirror = SessionMirror()
  var last: SessionView?
  for event in try events(name) { last = try mirror.receive(event) }
  return last!
}

extension SessionView {
  var calls: [ToolCall] {
    transcript.entries.flatMap { entry -> [ToolCall] in
      if case .step(let step) = entry { return step.toolCalls }
      return []
    }
  }
}

struct SessionViewTests {
  @Test func followsATurnThroughItsTools() throws {
    let view = try replay("turn")
    #expect(!view.session.running)
    #expect(view.activeTurnId == nil)
    guard case .user(let user) = view.transcript.entries.first else { Issue.record("no user message"); return }
    #expect(user.parts.count == 1)
    #expect(view.calls.map(\.name) == ["read", "edit", "shell"])
    #expect(view.calls.allSatisfy { $0.end != nil })
    guard case .completed(_, .fileChange(let changes)?) = view.calls[1].end?.outcome else { Issue.record("no file change"); return }
    #expect(changes.first?.type == "edit")
    guard case .completed(_, .command(let command)?) = view.calls[2].end?.outcome else { Issue.record("no command details"); return }
    #expect(command.exitCode == 0)
  }

  @Test func readOnlyRefusesTheWrite() throws {
    let view = try replay("readonly")
    #expect(view.config.mode == .readOnly)
    let writes = view.calls.filter { $0.name == "write" }
    #expect(!writes.isEmpty)
    for call in writes {
      guard case .failed(let message, _, _) = call.end?.outcome else { Issue.record("write was not refused"); continue }
      #expect(message.contains("Read-only"))
    }
  }

  @Test func aStoppedTurnSaysSo() throws {
    let view = try replay("stopped")
    #expect(view.transcript.entries.contains { if case .notice(let notice) = $0 { notice.kind == "stopped" } else { false } })
  }

  @Test func removalLeavesNoView() throws {
    var mirror = SessionMirror()
    for event in try events("stopped") { _ = try mirror.receive(event) }
    #expect(try mirror.receive(.removed) == nil)
  }

  @Test func aPatchNeedsAStateFirst() {
    var mirror = SessionMirror()
    #expect(throws: PatchError.self) { try mirror.receive(.patch([])) }
  }

  @Test func aLongConversationUpdatesQuickly() throws {
    var mirror = SessionMirror()
    var tree = JSON.null
    for event in try events("turn") {
      _ = try mirror.receive(event)
      if case .state(let view) = event { tree = view }
      if case .patch(let ops) = event { try apply(ops, to: &tree) }
    }
    guard case .object(var view) = tree, case .object(var transcript)? = view["transcript"],
      case .array(let entries)? = transcript["entries"] else { Issue.record("no entries"); return }
    transcript["entries"] = .array((0..<100).flatMap { _ in entries })
    view["transcript"] = .object(transcript)
    _ = try mirror.receive(.state(.object(view)))
    let change = ops(#"[{"op":"replace","path":["context","used"],"value":1}]"#)
    let took = try ContinuousClock().measure { _ = try mirror.receive(.patch(change)) }
    #expect(took < .milliseconds(50))
  }
}

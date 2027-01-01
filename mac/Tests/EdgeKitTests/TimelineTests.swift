import Foundation
import Testing
@testable import EdgeKit

private func decode<T: Decodable>(_ type: T.Type, _ text: String) -> T { try! JSONDecoder().decode(type, from: Data(text.utf8)) }

private let idle = decode(Live.self, #"{"text":[],"reasoning":[],"compacting":false}"#)
private func step(_ id: String, turn: String = "t", thought: String = "", calls: [String] = [], outcome: String = #"{"type":"completed","finishReason":"stop"}"#) -> String {
  let parts = thought.isEmpty ? "" : #"{"_tag":"reasoning","text":"\#(thought)","time":{"started":0,"ended":1000}}"#
  let made = calls.map { #"{"id":"\#($0)","name":"read","input":"{\"path\":\"a\"}","started":0,"end":{"time":1,"outcome":{"type":"completed","content":[]}}}"# }
  return #"{"type":"step","id":"\#(id)","turnId":"\#(turn)","model":"m","started":0,"parts":[\#(parts)],"toolCalls":[\#(made.joined(separator: ","))],"end":{"time":2,"outcome":\#(outcome)}}"#
}
private func user(_ id: String) -> String { #"{"type":"user","id":"\#(id)","time":0,"parts":[{"type":"text","text":"hi"}]}"# }
private func entries(_ list: [String]) -> [Entry] { decode([Entry].self, "[\(list.joined(separator: ","))]") }

private func kinds(_ items: [Item]) -> [String] {
  items.map {
    switch $0.content {
    case .user: "user"
    case .text: "text"
    case .activity: "activity"
    case .turnEnd: "turnEnd"
    case .notice: "notice"
    case .compaction: "compaction"
    case .modelSwitched: "modelSwitched"
    case .failure: "failure"
    }
  }
}

private func call(_ name: String, _ input: String, outcome: String? = nil, started: Bool = true) -> ToolCall {
  ToolCall(id: UUID().uuidString, name: name, input: input, started: started ? 0 : nil,
    end: outcome.map { decode(ToolCall.End.self, #"{"time":1,"outcome":\#($0)}"#) })
}

struct TimelineTests {
  @Test func saysHowLong() {
    #expect(duration(45_000) == "45s")
    #expect(duration(75_000) == "1m 15s")
    #expect(duration(7_500_000) == "2h 5m")
  }

  @Test func saysWhatAToolDid() {
    let read = toolLine(call("read", #"{"path":"/x/sum.ts"}"#, outcome: #"{"type":"completed","content":[]}"#))
    #expect([read.label, read.target] == ["Read", "sum.ts"])
    let shell = toolLine(call("shell", #"{"command":"ls\npwd"}"#))
    #expect([shell.label, shell.target] == ["Running", "ls"])
    #expect(toolLine(call("shell", "{}", outcome: #"{"type":"interrupted"}"#, started: false)).label == "Not run")
    let failed = toolLine(call("shell", #"{"command":"x"}"#, outcome: #"{"type":"completed","content":[],"details":{"type":"command","exitCode":2,"durationMs":5,"timedOut":false}}"#))
    #expect(failed.detail == "exit code 2")
  }

  @Test func foldsThinkingAndCallsIntoOneRow() {
    let items = timeline(entries([user("u"), step("a", thought: "x", calls: ["1"]), step("b", thought: "y", calls: ["2"])]), live: idle, running: false)
    #expect(kinds(items) == ["user", "activity", "turnEnd"])
    guard case .activity(let row, let calls, _) = items[1].content else { return }
    #expect(row.count == 4 && calls.count == 2)
    #expect(activitySummary(row, calls) == "Read 2 files")
  }

  @Test func hidesAFailureThatWasRetried() {
    let failed = #"{"type":"failed","failure":{"type":"server","message":"boom","retryable":true}}"#
    let items = timeline(entries([user("u"), step("a", thought: "x", outcome: failed), step("b", calls: ["1"])]), live: idle, running: false)
    #expect(!kinds(items).contains("failure"))
    let last = timeline(entries([user("u"), step("a", outcome: failed)]), live: idle, running: false)
    #expect(kinds(last).contains("failure"))
  }

  @Test func keepsAQueuedMessageInsideItsTurn() {
    let items = timeline(entries([user("u"), step("a", calls: ["1"]), user("v"), step("b", calls: ["2"])]), live: idle, running: false)
    #expect(kinds(items) == ["user", "activity", "user", "activity", "turnEnd"])
  }

  @Test func showsTheRecordedTurn() throws {
    let view = try replay("turn")
    let items = timeline(view.transcript.entries, live: view.live, running: view.session.running)
    #expect(kinds(items).first == "user")
    #expect(kinds(items).last == "turnEnd")
    #expect(kinds(items).contains("text"))
    #expect(Set(items.map(\.id)).count == items.count)
  }

  @Test func comparesAnEdit() {
    let lines = editDiff("a\nb\nc", "a\nB\nc")
    #expect(lines.map(\.mark) == [" ", "-", "+", " "])
    #expect(printedOutput("one\r\ntwo\r50%\r100%") == "one\ntwo\n50%\n100%")
  }
}

import Foundation
import Testing
@testable import EdgeKit

private func chunk(_ values: String) -> String { #"{"_tag":"Chunk","requestId":"1","values":[\#(values)]}"# }
private func payload(_ value: Int) -> String { chunk(#"{"_tag":"payload","payload":\#(value)}"#) }

/// Connections one after another, each a list of lines that ends cleanly or drops.
private actor Script {
  var connections: [(lines: [String], drops: Bool)]
  init(_ connections: [(lines: [String], drops: Bool)]) { self.connections = connections }
  func open() -> AsyncThrowingStream<String, Error> {
    let next = connections.isEmpty ? ([#"{"_tag":"Exit","exit":{"_tag":"Failure","cause":{"_tag":"Fail","error":{"_tag":"Done"}}}}"#], false) : connections.removeFirst()
    return AsyncThrowingStream { stream in
      for line in next.0 { stream.yield(line) }
      stream.finish(throwing: next.1 ? URLError(.networkConnectionLost) : nil)
    }
  }
}

struct StreamTests {
  @Test func readsAChunk() throws {
    let line = chunk(#"{"_tag":"keepalive"},{"_tag":"payload","payload":1},{"_tag":"payload","payload":"two"}"#)
    #expect(try frames(line) == [.keepalive, .value(.number(1)), .value(.string("two"))])
    #expect(try frames(chunk(#"{"_tag":"terminated"}"#)) == [.terminated])
    #expect(try frames(chunk(#"{"a":true}"#)) == [.value(.object(["a": .bool(true)]))])
  }

  @Test func readsTheEndOfACall() throws {
    #expect(try frames(#"{"_tag":"Exit","exit":{"_tag":"Success","value":2}}"#) == [.success(.number(2))])
    #expect(try frames(#"{"_tag":"Exit","exit":{"_tag":"Success"}}"#) == [.success(.null)])
  }

  @Test(arguments: [
    (#"{"_tag":"X","message":"Said so."}"#, "Said so."),
    (#"{"_tag":"InvalidSessionRequest","reason":"model_without_tools"}"#, "This model cannot use tools, so it cannot run the agent. Choose another model."),
    (#"{"_tag":"SessionStorageFailed","reason":"unwritable"}"#, "This change could not be saved to conversation history."),
    (#"{"_tag":"SessionNotFound","sessionId":"a"}"#, "This conversation no longer exists."),
    (#"{"_tag":"Other"}"#, "Other"),
  ]) func saysWhyACallFailed(_ error: String, _ message: String) throws {
    let line = #"{"_tag":"Exit","exit":{"_tag":"Failure","cause":{"_tag":"Fail","error":\#(error)}}}"#
    guard case .failure(let failure) = try frames(line).first else { Issue.record("no failure"); return }
    #expect(failure.message == message)
  }

  @Test func refusesWhatIsNotJSON() {
    #expect(throws: (any Error).self) { try frames("<html>") }
  }

  @Test func resubscribesAfterADropAndAShutdown() async {
    let script = Script([([payload(1)], true), ([chunk(#"{"_tag":"terminated"}"#)], false), ([payload(2)], false)])
    var seen: [JSON] = []
    var ended: ServiceFailure?
    do {
      for try await value in subscribe(retry: .milliseconds(1), open: { await script.open() }) { seen.append(value) }
    } catch { ended = error as? ServiceFailure }
    #expect(seen == [.number(1), .number(2)])
    #expect(ended?.tag == "Done")
  }

  @Test func refusesAnotherVersion() {
    #expect(incompatibility(rpcVersion: 35) == nil)
    #expect(incompatibility(rpcVersion: 34) == "This Edge service speaks a different version (rpc 34, expected 35). Quit other copies of Edge and reopen.")
  }
}

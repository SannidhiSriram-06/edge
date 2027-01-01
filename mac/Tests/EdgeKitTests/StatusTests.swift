import Foundation
import Testing
@testable import EdgeKit

private func live(_ fields: String) -> Live {
  try! JSONDecoder().decode(Live.self, from: Data(#"{"text":[],"reasoning":[],"compacting":false\#(fields)}"#.utf8))
}

struct StatusTests {
  @Test func saysWhatTheTurnWaitsOn() {
    #expect(status(live(""), now: 0)?.title == "Working")
    let loading = #","stepId":"a","phase":{"phase":{"type":"model_loading","stage":"loading_weights"},"progress":{"type":"model_loading","details":{"kind":"weights","completed_bytes":1073741824,"total_bytes":2147483648}}}"#
    #expect(status(live(loading), now: 0) == Status(title: "Loading model", detail: "Importing weights · 50% · 1.0 / 2.0 GB"))
    let prefill = #","stepId":"a","phase":{"phase":{"type":"prefill"},"progress":{"type":"prefill","completedTokens":10,"totalTokens":40,"cachedTokens":5}}"#
    #expect(status(live(prefill), now: 0) == Status(title: "Processing prompt", detail: "25% · 10 / 40 tokens · 5 cached"))
    #expect(status(live(#","retryAt":2500"#), now: 0) == Status(title: "Retrying", detail: "in 3 s"))
    #expect(status(live(#","stepId":"a","phase":{"phase":{"type":"generating"}}"#), now: 0) == nil)
  }

  @Test func makesOutputSafeToShow() {
    #expect(shownOutput("\u{1B}[31mred\u{1B}[0m\r\n10%\r20%") == "red\n10%\n20%")
    let long = shownOutput((1...3000).map(String.init).joined(separator: "\n"))
    #expect(long.hasPrefix("[1000 earlier lines not shown]\n1001\n"))
    #expect(long.hasSuffix("\n3000"))
    #expect(shownOutput(String(repeating: "x", count: 500_000)).count < 101_000)
  }
}

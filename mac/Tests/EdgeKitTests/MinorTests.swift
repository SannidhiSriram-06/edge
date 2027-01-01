import Foundation
import Testing
@testable import EdgeKit

struct MinorTests {
  @Test func aLineWithBackticksIsNotAFence() {
    #expect(blocks("```foo``` is a command\n\nmore") == [.paragraph("```foo``` is a command"), .paragraph("more")])
  }

  @Test func readsATokenLimitOrRefusesIt() {
    #expect(tokenLimit("32,768") == .limit(32768))
    #expect(tokenLimit(" 100 ") == .limit(100))
    #expect(tokenLimit("") == .modelDefault)
    for bad in ["32k", "-5", "0", "1.5", "3000000"] { #expect(tokenLimit(bad) == .invalid, "\(bad)") }
  }

  /// The transcript stays at its end until the reader moves up, however they scroll.
  @Test func followsUntilTheReaderMovesUp() {
    #expect(follows(was: true, from: 500, to: 400, visible: 100, content: 600) == false)
    #expect(follows(was: false, from: 300, to: 490, visible: 100, content: 600) == true)
    // The reply grew below, so the reader did not move.
    #expect(follows(was: true, from: 500, to: 500, visible: 100, content: 900) == true)
    #expect(follows(was: false, from: 100, to: 200, visible: 100, content: 900) == false)
  }

  @Test func namesWhatTheModelMenuHolds() {
    #expect(modelLabel("Liquid", available: 2) == "Liquid")
    #expect(modelLabel(nil, available: 2) == "Choose a model")
    #expect(modelLabel(nil, available: 0) == "No model downloaded")
  }

  @Test func saysWhenAttachmentsAreLeftBehind() {
    #expect(leftBehind([[.text("a")]]) == nil)
    #expect(leftBehind([[.text("a"), .file(name: "p.png")], [.file(name: "q.pdf")]])
      == "Attachments can't be added from this app yet, so these were left out: p.png, q.pdf.")
  }

  @Test func resendsAFailedMessageUnderItsOwnIDs() {
    var drafts = Drafts()
    drafts.failed("hi", in: nil, as: SentIDs(session: "s", message: "m"))
    #expect(drafts[nil] == "hi")
    #expect(drafts.ids(for: "hi", in: nil) == SentIDs(session: "s", message: "m"))
    #expect(drafts.ids(for: "hi there", in: nil) == nil)
    drafts.sent(in: nil)
    #expect(drafts.ids(for: "hi", in: nil) == nil)
  }

  @Test(arguments: [
    (#"{"_tag":"ModelDefaultsFailed","reason":"unreadable"}"#, "Saved model defaults could not be read. Check access to the Edge configuration."),
    (#"{"_tag":"ModelDefaultsFailed","reason":"unwritable"}"#, "Model defaults could not be saved. Check access to the Edge configuration and try again."),
  ]) func saysWhyDefaultsFailed(_ error: String, _ message: String) throws {
    guard case .failure(let failure) = try frames(#"{"_tag":"Exit","exit":{"_tag":"Failure","cause":{"error":\#(error)}}}"#).first else { Issue.record("no failure"); return }
    #expect(failure.message == message)
  }

  /// `PatchOp` of `schemas/session.ts`: a move names `from` and `to`.
  @Test func appliesAMoveAsTheServiceWritesIt() throws {
    #expect(try patched(#"{"a":[1]}"#, #"[{"op":"move","from":["a"],"to":["b"]}]"#) == json(#"{"b":[1]}"#))
  }
}

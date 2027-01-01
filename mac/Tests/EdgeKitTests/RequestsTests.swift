import Foundation
import Testing
@testable import EdgeKit

struct RequestsTests {
  @Test func makesIDsTheServiceAccepts() {
    let ids = (0..<1000).map { _ in newID() }
    #expect(ids.allSatisfy { $0.count == 12 && $0.first!.isLetter && $0.allSatisfy { $0.isLetter && $0.isLowercase || $0.isNumber } })
    #expect(Set(ids).count == 1000)
  }

  @Test func leavesOutWhatIsNotChosen() {
    let bare = sendPayload(session: "s", message: "m", text: "hi", mode: .readOnly, cwd: "/x", model: "mm", reasoningEffort: nil, saved: nil)
    #expect(bare["reasoningEffort"] == nil)
    #expect(bare["mode"] as? String == "read_only")
    #expect((bare["settings"] as? [String: Any])?.count == 1)
    #expect((bare["uploads"] as? [Any])?.isEmpty == true)
  }

  @Test func sendsTheModelsSavedChatSettings() {
    let saved = json(#"{"reasoningEffort":"high","settings":{"maxOutputTokens":100,"seed":7,"stop":["x"],"temperature":1}}"#)
    let settings = sendPayload(session: "s", message: "m", text: "hi", mode: .full, cwd: "/x", model: "mm", reasoningEffort: "high", saved: saved)["settings"] as! [String: Any]
    #expect(Set(settings.keys) == ["maxOutputTokens", "seed", "stop"])
    #expect(settings["stop"] as? [String] == ["x"])
  }

  @Test func choosesAReasoningLevelTheModelHas() {
    #expect(effort(offered: [], mandatory: false, selected: "high", fallback: nil) == nil)
    #expect(effort(offered: ["none", "high"], mandatory: false, selected: "high", fallback: "none") == "high")
    #expect(effort(offered: ["none", "high"], mandatory: false, selected: "low", fallback: "high") == "high")
    #expect(effort(offered: ["none", "high"], mandatory: false, selected: nil, fallback: nil) == "none")
    #expect(effort(offered: ["none", "off", "high"], mandatory: true, selected: "none", fallback: nil) == "high")
  }

  @Test func givesBackAWithdrawnMessage() {
    let parts: [Part] = [.text("read "), .fileMention(path: "/a/b.txt"), .text(" with "), .skill(name: "x"), .file(name: "p.png")]
    #expect(composed(parts) == "read @/a/b.txt with $x")
    #expect(restored([[.text("one")], [.text("two")]], before: "typed") == "one\n\ntwo\n\ntyped")
    #expect(restored([], before: "typed") == "typed")
  }
}

struct RecentsTests {
  @Test func groupsChatsByFolderNewestFirst() {
    func chat(_ id: String, _ cwd: String, _ updated: Double) -> Recent {
      try! JSONDecoder().decode(Recent.self, from: Data(#"{"id":"\#(id)","title":"t","cwd":"\#(cwd)","running":false,"time":{"created":0,"updated":\#(updated)}}"#.utf8))
    }
    let groups = grouped([chat("a", "/Users/me", 1), chat("b", "/x/app", 3), chat("c", "/x/app/", 2), chat("d", "/Users/me", 4)], home: "/Users/me")
    #expect(groups.map(\.label) == ["Home", "app"])
    #expect(groups.map { $0.sessions.map(\.id) } == [["d", "a"], ["b", "c"]])
  }
}

struct SettingsTests {
  @Test func keepsEveryOtherSavedSetting() {
    let saved = json(#"{"reasoningEffort":"none","settings":{"seed":7,"stop":["x"],"maxOutputTokens":5}}"#)
    #expect(modelDefaults(saved, sampling: .object([:]), reasoningEffort: "high", maxOutputTokens: 100)
      == json(#"{"reasoningEffort":"high","settings":{"seed":7,"stop":["x"],"maxOutputTokens":100}}"#))
    #expect(modelDefaults(saved, sampling: .object([:]), reasoningEffort: nil, maxOutputTokens: nil) == json(#"{"settings":{"seed":7,"stop":["x"]}}"#))
    #expect(modelDefaults(nil, sampling: .object([:]), reasoningEffort: nil, maxOutputTokens: nil) == json(#"{"settings":{"stop":[]}}"#))
  }

  @Test func savesTheSamplingInForceNotAnOldCopy() {
    // The service replaces a model's sampling with what comes with its defaults.
    let stale = json(#"{"settings":{"stop":[],"temperature":1,"topK":5}}"#)
    #expect(modelDefaults(stale, sampling: json(#"{"temperature":0.5}"#), reasoningEffort: nil, maxOutputTokens: nil)
      == json(#"{"settings":{"stop":[],"temperature":0.5}}"#))
  }

  @Test func changesOnlyTheTemperature() {
    let sampling = json(#"{"topP":0.9,"temperature":1}"#)
    #expect(withTemperature(sampling, 0.5) == json(#"{"topP":0.9,"temperature":0.5}"#))
    #expect(withTemperature(sampling, nil) == json(#"{"topP":0.9}"#))
  }
}

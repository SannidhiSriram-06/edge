import Foundation
import Testing
@testable import EdgeKit

func json(_ text: String) -> JSON { try! JSONDecoder().decode(JSON.self, from: Data(text.utf8)) }
func ops(_ text: String) -> [PatchOp] { try! JSONDecoder().decode([PatchOp].self, from: Data(text.utf8)) }

func patched(_ tree: String, _ patch: String) throws -> JSON {
  var value = json(tree)
  try apply(ops(patch), to: &value)
  return value
}

struct PatchTests {
  @Test(arguments: [
    (#"{"a":{"b":"x"}}"#, #"[{"op":"replace","path":["a","b"],"value":"y"}]"#, #"{"a":{"b":"y"}}"#),
    (#"{"a":{}}"#, #"[{"op":"replace","path":["a","b"],"value":true}]"#, #"{"a":{"b":true}}"#),
    (#"["a","c"]"#, #"[{"op":"add","path":[1],"value":"b"}]"#, #"["a","b","c"]"#),
    (#"["a"]"#, #"[{"op":"add","path":[1],"value":"b"}]"#, #"["a","b"]"#),
    (#"{"a":1,"b":2}"#, #"[{"op":"remove","path":["a"]}]"#, #"{"b":2}"#),
    (#"[1,2,3]"#, #"[{"op":"remove","path":[1]}]"#, #"[1,3]"#),
    (#"{"a":[1]}"#, #"[{"op":"move","from":["a"],"path":["b"]}]"#, #"{"b":[1]}"#),
    (#"{"a":1}"#, #"[{"op":"replace","path":[],"value":null}]"#, "null"),
  ]) func applies(_ tree: String, _ patch: String, _ result: String) throws {
    #expect(try patched(tree, patch) == json(result))
  }

  @Test(arguments: [
    (#"{"entries":[1]}"#, #"[{"op":"replace","path":["entries",3],"value":2}]"#),
    (#"{"a":"text"}"#, #"[{"op":"replace","path":["a","b"],"value":2}]"#),
    (#"{"a":1}"#, #"[{"op":"remove","path":["b"]}]"#),
    (#"[1]"#, #"[{"op":"add","path":[5],"value":2}]"#),
  ]) func refuses(_ tree: String, _ patch: String) {
    #expect(throws: PatchError.self) { try patched(tree, patch) }
  }
}

/// One step in a path into a JSON tree.
public enum PathKey: Decodable, Equatable, Sendable {
  case key(String), index(Int)

  public init(from decoder: Decoder) throws {
    let value = try decoder.singleValueContainer()
    if let index = try? value.decode(Int.self) { self = .index(index) }
    else { self = .key(try value.decode(String.self)) }
  }
}

/// A change the service sends to a watched view: `PatchOp` of `schemas/session.ts`.
public enum PatchOp: Decodable, Equatable, Sendable {
  case add([PathKey], JSON), replace([PathKey], JSON), remove([PathKey]), move(from: [PathKey], to: [PathKey])

  private enum Keys: String, CodingKey { case op, path, value, from, to }
  public init(from decoder: Decoder) throws {
    let object = try decoder.container(keyedBy: Keys.self)
    func path(_ key: Keys) throws -> [PathKey] { try object.decode([PathKey].self, forKey: key) }
    switch try object.decode(String.self, forKey: .op) {
    case "add": self = .add(try path(.path), try object.decode(JSON.self, forKey: .value))
    case "replace": self = .replace(try path(.path), try object.decode(JSON.self, forKey: .value))
    case "remove": self = .remove(try path(.path))
    case "move": self = .move(from: try path(.from), to: try path(.to))
    case let other:
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown patch \(other)"))
    }
  }
}

public struct PatchError: Error, Equatable { public let message: String }

public func apply(_ ops: [PatchOp], to tree: inout JSON) throws {
  for op in ops {
    switch op {
    case .add(let path, let value): try change(&tree, path[...], .set(value, inserting: true))
    case .replace(let path, let value): try change(&tree, path[...], .set(value, inserting: false))
    case .remove(let path): try change(&tree, path[...], .remove)
    case .move(let from, let to):
      let value = try change(&tree, from[...], .remove)
      try change(&tree, to[...], .set(value, inserting: true))
    }
  }
}

private enum Change { case set(JSON, inserting: Bool), remove }

/// Changes the value at `path` in place, returning what was removed.
@discardableResult
private func change(_ tree: inout JSON, _ path: ArraySlice<PathKey>, _ edit: Change) throws -> JSON {
  guard let key = path.first else {
    guard case .set(let value, _) = edit else { throw PatchError(message: "the root can't be removed") }
    tree = value
    return .null
  }
  let rest = path.dropFirst()
  // The container is taken out of the tree while it changes, so it is not copied.
  switch (tree, key) {
  case (.object(var object), .key(let name)):
    tree = .null
    defer { tree = .object(object) }
    if !rest.isEmpty {
      guard var child = object.removeValue(forKey: name) else { throw PatchError(message: "no \(name)") }
      defer { object[name] = child }
      return try change(&child, rest, edit)
    }
    switch edit {
    case .set(let value, _): object[name] = value; return .null
    case .remove:
      guard let old = object.removeValue(forKey: name) else { throw PatchError(message: "no \(name)") }
      return old
    }
  case (.array(var array), .index(let index)):
    tree = .null
    defer { tree = .array(array) }
    if rest.isEmpty, case .set(let value, true) = edit {
      guard index >= 0, index <= array.count else { throw PatchError(message: "no place \(index)") }
      array.insert(value, at: index)
      return .null
    }
    guard array.indices.contains(index) else { throw PatchError(message: "no item \(index)") }
    if !rest.isEmpty { return try change(&array[index], rest, edit) }
    switch edit {
    case .set(let value, _): array[index] = value; return .null
    case .remove: return array.remove(at: index)
    }
  default:
    throw PatchError(message: "the path runs into a value that holds nothing")
  }
}

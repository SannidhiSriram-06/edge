/// One step in a path into a JSON tree.
public enum PathKey: Decodable, Equatable, Sendable {
  case key(String), index(Int)

  public init(from decoder: Decoder) throws {
    let value = try decoder.singleValueContainer()
    if let index = try? value.decode(Int.self) { self = .index(index) }
    else { self = .key(try value.decode(String.self)) }
  }
}

/// A change the service sends to a watched view.
public struct PatchOp: Decodable, Equatable, Sendable {
  public let op: String
  public let path: [PathKey]
  public let value: JSON?
  public let from: [PathKey]?

  private enum Keys: String, CodingKey { case op, path, value, from }
  public init(from decoder: Decoder) throws {
    let object = try decoder.container(keyedBy: Keys.self)
    op = try object.decode(String.self, forKey: .op)
    path = try object.decode([PathKey].self, forKey: .path)
    // A value of null is a value: `decodeIfPresent` would drop it.
    value = object.contains(.value) ? try object.decode(JSON.self, forKey: .value) : nil
    from = try object.decodeIfPresent([PathKey].self, forKey: .from)
  }
}

public struct PatchError: Error, Equatable { public let message: String }

public func apply(_ ops: [PatchOp], to tree: inout JSON) throws {
  for op in ops {
    switch op.op {
    case "add", "replace":
      guard let value = op.value else { throw PatchError(message: "\(op.op) without a value") }
      try change(&tree, op.path[...], .set(value, inserting: op.op == "add"))
    case "remove":
      try change(&tree, op.path[...], .remove)
    case "move":
      guard let from = op.from else { throw PatchError(message: "move without a source") }
      let value = try change(&tree, from[...], .remove)
      try change(&tree, op.path[...], .set(value, inserting: true))
    default:
      throw PatchError(message: "unknown patch \(op.op)")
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

import Foundation

/// A value from the service's JSON. A missing field reads as null, so screens show what is there.
struct J {
  let raw: Any?
  init(_ raw: Any?) { self.raw = raw }
  subscript(_ key: String) -> J { J((raw as? [String: Any])?[key]) }
  var array: [J] { (raw as? [Any])?.map { J($0) } ?? [] }
  var string: String { raw as? String ?? "" }
  var tag: String { self["_tag"].string }
  var double: Double { (raw as? NSNumber)?.doubleValue ?? 0 }
  var bool: Bool { (raw as? NSNumber)?.boolValue ?? false }
  var exists: Bool { raw != nil && !(raw is NSNull) }
}

struct ServiceError: LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

/// The Edge service on this Mac: found on its port, or started with the bundled `edge serve`.
actor Service {
  static let base = URL(string: "http://127.0.0.1:10200")!
  private var instance: String?
  private var child: Process?

  private func health() async -> String? {
    var request = URLRequest(url: Self.base.appendingPathComponent("health"))
    request.timeoutInterval = 2
    guard let (data, _) = try? await URLSession.shared.data(for: request),
      let body = try? JSONSerialization.jsonObject(with: data), J(body)["service"].string == "magnitude-acn",
      J(body)["state"].tag == "Ready"
    else { return nil }
    return J(body)["id"].string
  }

  func connect() async throws -> String {
    if let id = await health() { instance = id; return id }
    if child?.isRunning != true {
      guard let command = Bundle.main.url(forResource: "edge", withExtension: nil) else {
        throw ServiceError(message: "The Edge service isn't running, and this build doesn't carry it.")
      }
      let process = Process()
      process.executableURL = command
      process.arguments = ["serve"]
      process.standardOutput = FileHandle.nullDevice
      process.standardError = FileHandle.nullDevice
      try process.run()
      child = process
    }
    for _ in 0..<120 {
      if let id = await health() { instance = id; return id }
      try await Task.sleep(nanoseconds: 500_000_000)
    }
    throw ServiceError(message: "The Edge service didn't start.")
  }

  func stop() { child?.terminate() }

  /// One call. A streaming method answers with its first value, which is its current state.
  func call(_ tag: String, _ payload: [String: Any] = [:]) async throws -> J {
    var id: String
    if let known = instance { id = known } else { id = try await connect() }
    var request = URLRequest(url: Self.base.appendingPathComponent("rpc"))
    request.httpMethod = "POST"
    request.timeoutInterval = 60
    request.setValue("application/ndjson", forHTTPHeaderField: "content-type")
    var body = try JSONSerialization.data(withJSONObject: ["_tag": "Request", "id": "1", "tag": tag, "payload": payload, "headers": [Any]()])
    body.append(0x0A)
    request.httpBody = body
    for attempt in 0..<2 {
      request.setValue(id, forHTTPHeaderField: "x-magnitude-acn-id")
      let (bytes, response) = try await URLSession.shared.bytes(for: request)
      // The service restarted since we last spoke to it.
      if (response as? HTTPURLResponse)?.statusCode == 409 && attempt == 0 { id = try await connect(); continue }
      for try await line in bytes.lines {
        let message = J(try JSONSerialization.jsonObject(with: Data(line.utf8)))
        if message.tag == "Chunk" { return message["values"].array.first ?? J(nil) }
        if message.tag == "Exit" {
          let exit = message["exit"]
          if exit.tag == "Success" { return exit["value"] }
          let error = exit["cause"]["error"]
          throw ServiceError(message: error["message"].exists ? error["message"].string : "\(tag) failed (\(error.tag))")
        }
      }
      break
    }
    throw ServiceError(message: "\(tag): the service closed the connection.")
  }
}

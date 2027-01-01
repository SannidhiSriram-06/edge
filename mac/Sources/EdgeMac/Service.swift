import EdgeKit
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

  private func health() async throws -> String? {
    var request = URLRequest(url: Self.base.appendingPathComponent("health"))
    request.timeoutInterval = 2
    guard let (data, _) = try? await URLSession.shared.data(for: request),
      let body = try? JSONSerialization.jsonObject(with: data), J(body)["service"].string == "magnitude-acn",
      J(body)["state"].tag == "Ready"
    else { return nil }
    if let problem = incompatibility(rpcVersion: Int(J(body)["rpcVersion"].double)) { throw ServiceError(message: problem) }
    return J(body)["id"].string
  }

  func connect() async throws -> String {
    if let id = try await health() { instance = id; return id }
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
      if let id = try await health() { instance = id; return id }
      try await Task.sleep(nanoseconds: 500_000_000)
    }
    throw ServiceError(message: "The Edge service didn't start.")
  }

  func stop() { child?.terminate() }

  /// The lines of one answer. A connection silent for `quiet` seconds fails.
  private func lines(_ tag: String, _ body: Data, quiet: TimeInterval) async throws -> AsyncThrowingStream<String, Error> {
    var id: String
    if let known = instance { id = known } else { id = try await connect() }
    var request = URLRequest(url: Self.base.appendingPathComponent("rpc"))
    request.httpMethod = "POST"
    request.timeoutInterval = quiet
    request.setValue("application/ndjson", forHTTPHeaderField: "content-type")
    request.httpBody = body
    for attempt in 0..<2 {
      request.setValue(id, forHTTPHeaderField: "x-magnitude-acn-id")
      let (bytes, response) = try await URLSession.shared.bytes(for: request)
      let status = (response as? HTTPURLResponse)?.statusCode ?? 0
      // The service restarted since we last spoke to it.
      if status == 409 && attempt == 0 { instance = nil; id = try await connect(); continue }
      if status != 200 { instance = nil; throw URLError(.badServerResponse) }
      return AsyncThrowingStream { output in
        let task = Task {
          do {
            for try await line in EdgeKit.lines(of: bytes) { output.yield(line) }
            output.finish()
          } catch {
            output.finish(throwing: error)
          }
        }
        output.onTermination = { _ in task.cancel() }
      }
    }
    throw URLError(.badServerResponse)
  }

  private static func body(_ tag: String, _ payload: [String: Any]) throws -> Data {
    var body = try JSONSerialization.data(withJSONObject: ["_tag": "Request", "id": "1", "tag": tag, "payload": payload, "headers": [Any]()])
    body.append(0x0A)
    return body
  }

  /// One call. A streaming method answers with its first value, which is its current state.
  func call(_ tag: String, _ payload: [String: Any] = [:]) async throws -> J {
    for try await line in try await lines(tag, Self.body(tag, payload), quiet: 60) {
      for frame in try frames(line) {
        switch frame {
        case .value(let value), .success(let value): return J(value.foundation)
        case .failure(let failure): throw failure
        case .keepalive, .terminated: break
        }
      }
    }
    throw ServiceError(message: "\(tag): the service closed the connection.")
  }

  /// A call's answer as the JSON tree it is.
  func value(_ tag: String) async throws -> JSON {
    let answer = try await call(tag)
    return try JSONDecoder().decode(JSON.self, from: JSONSerialization.data(withJSONObject: answer.raw ?? NSNull(), options: .fragmentsAllowed))
  }

  /// Every value of a subscription, across reconnections.
  nonisolated func stream(_ tag: String, _ payload: [String: Any] = [:]) -> AsyncThrowingStream<JSON, Error> {
    do {
      let body = try Self.body(tag, payload)
      // Keepalives arrive every 5 s, so 15 s of silence is a dead connection.
      return subscribe { try await self.lines(tag, body, quiet: 15) }
    } catch {
      return AsyncThrowingStream { $0.finish(throwing: error) }
    }
  }
}

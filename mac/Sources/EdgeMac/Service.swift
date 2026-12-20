import Foundation

/// The protocol revision this client is written against (`MAGNITUDE_RPC_VERSION`).
let rpcVersion = 28

struct ServiceError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// The one owner of the connection to the local Edge service: Effect RPC as newline-delimited JSON.
actor Service {
    static let shared = Service()
    private let origin = URL(string: "http://127.0.0.1:10100")!
    private var instance: String?
    private let owner = ServiceOwner()

    private struct Health: Decodable {
        struct State: Decodable { let _tag: String }
        let id: String
        let rpcVersion: Int
        let state: State
        /// The service answers health before it serves requests.
        var ready: Bool { state._tag == "Ready" }
    }

    private func health() async throws -> Health {
        var request = URLRequest(url: origin.appendingPathComponent("health"))
        request.timeoutInterval = 3
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONDecoder().decode(Health.self, from: data)
    }

    /// Finds the running service, or starts the one bundled with the installed Edge app.
    private func connect() async throws -> String {
        if let instance { return instance }
        var found = try? await health()
        // A service answering that this app did not start belongs to Magnitude.
        let borrowed = found != nil && !owner.isRunning
        if borrowed { await MainActor.run { AppModel.shared.otherService = true } }
        if found == nil && !owner.isRunning { try owner.start() }
        for _ in 0..<120 where found?.ready != true {
            try await Task.sleep(for: .milliseconds(500))
            found = try? await health()
        }
        guard let found, found.ready else { throw ServiceError(message: "The Edge service did not start. Quit Magnitude or anything else using port 10100, then reopen Edge. Details are in ~/.magnitude/logs/service.log.") }
        guard found.rpcVersion == rpcVersion else {
            throw ServiceError(message: "The service speaks protocol \(found.rpcVersion); this app needs \(rpcVersion). Update both to the same version, or quit Magnitude and reopen Edge.")
        }
        instance = found.id
        return found.id
    }

    /// Stops the service only if this app started it.
    func shutdown() { owner.stop() }

    private func request(_ tag: String, _ payload: [String: Any]) async throws -> URLRequest {
        let id = try await connect()
        var request = URLRequest(url: origin.appendingPathComponent("rpc"))
        request.httpMethod = "POST"
        request.setValue("application/ndjson", forHTTPHeaderField: "content-type")
        request.setValue(id, forHTTPHeaderField: "x-magnitude-acn-id")
        let message: [String: Any] = ["_tag": "Request", "id": "1", "tag": tag, "payload": payload, "headers": [Any]()]
        request.httpBody = try JSONSerialization.data(withJSONObject: message) + Data("\n".utf8)
        return request
    }

    private func check(_ response: URLResponse) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode, status != 200 else { return }
        instance = nil  // 409: the service restarted; the next call finds the new one.
        throw ServiceError(message: "The service refused the request (\(status)). Try again.")
    }

    /// One request and its result, as raw JSON of the success value.
    @discardableResult
    func call(_ tag: String, _ payload: [String: Any] = [:], timeout: TimeInterval = 60) async throws -> Data {
        var request = try await request(tag, payload)
        request.timeoutInterval = timeout
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await URLSession.shared.data(for: request) }
        catch { instance = nil; throw error }
        try check(response)
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let message = try JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  message["_tag"] as? String == "Exit", let exit = message["exit"] as? [String: Any] else { continue }
            if exit["_tag"] as? String == "Success" {
                return try JSONSerialization.data(withJSONObject: exit["value"] ?? NSNull(), options: .fragmentsAllowed)
            }
            throw ServiceError(message: Self.describe(exit["cause"]))
        }
        throw ServiceError(message: "The service gave no answer.")
    }

    func query<Value: Decodable>(_ tag: String, _ payload: [String: Any] = [:], timeout: TimeInterval = 60, as type: Value.Type = Value.self) async throws -> Value {
        try JSONDecoder().decode(type, from: try await call(tag, payload, timeout: timeout))
    }

    /// A subscription: each domain value of its `payload` frames, keepalives consumed.
    nonisolated func subscribe<Value: Decodable & Sendable>(_ tag: String, _ payload: [String: String] = [:], as type: Value.Type) -> AsyncThrowingStream<Value, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = try await self.request(tag, payload)
                    request.timeoutInterval = 15  // Three missed keepalives.
                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    try await self.check(response)
                    for try await line in bytes.lines {
                        guard let message = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
                        if message["_tag"] as? String == "Exit" {
                            let exit = message["exit"] as? [String: Any]
                            if exit?["_tag"] as? String == "Failure" { throw ServiceError(message: Self.describe(exit?["cause"])) }
                            break
                        }
                        for item in message["values"] as? [[String: Any]] ?? [] where item["_tag"] as? String == "payload" {
                            let data = try JSONSerialization.data(withJSONObject: item["payload"] ?? NSNull(), options: .fragmentsAllowed)
                            continuation.yield(try JSONDecoder().decode(Value.self, from: data))
                        }
                    }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The reader-facing sentence for a failure, as the protocol's error classes word it.
    private static func describe(_ cause: Any?) -> String {
        func find(_ value: Any?) -> [String: Any]? {
            guard let object = value as? [String: Any] else { return nil }
            if let error = object["error"] as? [String: Any] { return error }
            return find(object["left"]) ?? find(object["right"])
        }
        guard let error = find(cause) else { return "The service could not complete this." }
        let reasons = [
            "model_unavailable": "This model is unavailable for text chat. Choose an installed text model.",
            "reasoning_unsupported": "This model does not support that reasoning level.",
            "vision_unsupported": "This model cannot view images. Choose a vision model or remove the attached image.",
            "not_latest_response": "Only the last response can be retried.",
            "title_changed": "This conversation was renamed meanwhile. Rename it again from its current title.",
        ]
        if let reason = error["reason"] as? String { return reasons[reason] ?? "The request failed: \(reason)." }
        switch error["_tag"] as? String {
        case "ChatNotFound": return "This conversation no longer exists."
        case "ChatBusy": return "A response is already running in this conversation."
        case let tag: return (error["detail"] ?? error["message"]) as? String ?? "The request failed (\(tag ?? "unknown"))."
        }
    }
}

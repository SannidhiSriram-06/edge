import Foundation

public let expectedRPCVersion = 35

public func incompatibility(rpcVersion: Int) -> String? {
  rpcVersion == expectedRPCVersion ? nil
    : "This Edge service speaks a different version (rpc \(rpcVersion), expected \(expectedRPCVersion)). Quit other copies of Edge and reopen."
}

/// A call the service answered with an error.
public struct ServiceFailure: LocalizedError, Equatable, Sendable {
  public let tag: String, message: String
  public var errorDescription: String? { message }

  init(_ error: JSON?) {
    var tag = "The service failed", reason = "", said: String?
    if case .string(let value)? = error?["_tag"] { tag = value }
    if case .string(let value)? = error?["reason"] { reason = value }
    if case .string(let value)? = error?["message"] { said = value }
    self.tag = tag
    // These errors carry only their reason; the words are the ones in `schemas/session.ts`.
    message = said ?? Self.words["\(tag).\(reason)"] ?? tag
  }

  private static let words = [
    "SessionNotFound.": "This conversation no longer exists.",
    "InvalidSessionRequest.model_unavailable": "This model is unavailable. Choose an installed model.",
    "InvalidSessionRequest.model_without_tools": "This model cannot use tools, so it cannot run the agent. Choose another model.",
    "InvalidSessionRequest.reasoning_unsupported": "This model does not support that reasoning level.",
    "InvalidSessionRequest.ids_in_use": "These IDs were already used for other messages.",
    "InvalidSessionRequest.no_such_message": "This conversation has no such message.",
    "InvalidSessionRequest.not_pending": "This message was already delivered.",
    "InvalidSessionRequest.title_changed": "This conversation was renamed meanwhile. Rename it again from its current title.",
    "InvalidSessionRequest.blob_rejected": "A file could not be added to this message.",
    "InvalidSessionRequest.no_such_output": "This saved output is unavailable.",
    "InvalidSessionRequest.invalid_working_directory": "Choose an existing folder that Edge can access.",
    "SessionStorageFailed.unavailable": "Conversation history could not be read or saved. Check access to the Edge data folder.",
    "SessionStorageFailed.unreadable": "Conversation history could not be read.",
    "SessionStorageFailed.unwritable": "This change could not be saved to conversation history.",
    "SessionStorageFailed.newer_version": "This conversation was saved by a newer Edge version. Update Edge to open it.",
    "SessionStorageFailed.unrecognized_format": "This conversation's file is not in a format Edge recognizes.",
    "ModelDefaultsFailed.unreadable": "Saved model defaults could not be read. Check access to the Edge configuration.",
    "ModelDefaultsFailed.unwritable": "Model defaults could not be saved. Check access to the Edge configuration and try again.",
  ]
}

/// What one line of an answer holds.
public enum Frame: Equatable, Sendable {
  case value(JSON), keepalive, terminated, success(JSON), failure(ServiceFailure)
}

/// The lines of an answer. Only a newline ends one: the service leaves U+2028 and U+0085 as they are
/// inside strings, where `AsyncBytes.lines` would also split.
public func lines<S: AsyncSequence & Sendable>(of bytes: S) -> AsyncThrowingStream<String, Error> where S.Element == UInt8 {
  AsyncThrowingStream { output in
    let task = Task {
      do {
        var line: [UInt8] = []
        for try await byte in bytes {
          if byte != 0x0A { line.append(byte); continue }
          output.yield(String(decoding: line, as: UTF8.self))
          line.removeAll(keepingCapacity: true)
        }
        if !line.isEmpty { output.yield(String(decoding: line, as: UTF8.self)) }
        output.finish()
      } catch {
        output.finish(throwing: error)
      }
    }
    output.onTermination = { _ in task.cancel() }
  }
}

/// The service cuts long text by UTF-16 units, which can leave half an emoji: an escaped lone surrogate
/// that `JSONDecoder` refuses along with the whole line. Each becomes U+FFFD.
private func wellFormed(_ line: String) -> String {
  guard line.contains("\\ud") || line.contains("\\uD") else { return line }
  var bytes = Array(line.utf8)
  /// The code unit escaped at `at`, if an escape starts there.
  func unit(_ at: Int) -> UInt16? {
    guard at + 5 < bytes.count, bytes[at] == UInt8(ascii: "\\"), bytes[at + 1] == UInt8(ascii: "u") else { return nil }
    return UInt16(String(decoding: bytes[(at + 2)...(at + 5)], as: UTF8.self), radix: 16)
  }
  var i = 0
  while i < bytes.count {
    guard bytes[i] == UInt8(ascii: "\\") else { i += 1; continue }
    // Any other escape is two bytes, so an escaped backslash is stepped over whole.
    guard let code = unit(i) else { i += 2; continue }
    if (0xD800..<0xDC00).contains(code), let low = unit(i + 6), (0xDC00..<0xE000).contains(low) { i += 12; continue }
    if (0xD800..<0xE000).contains(code) { bytes.replaceSubrange((i + 2)...(i + 5), with: Array("FFFD".utf8)) }
    i += 6
  }
  return String(decoding: bytes, as: UTF8.self)
}

public func frames(_ line: String) throws -> [Frame] {
  let message = try JSONDecoder().decode(JSON.self, from: Data(wellFormed(line).utf8))
  switch message["_tag"] {
  case .string("Chunk"):
    guard case .array(let values)? = message["values"] else { return [] }
    return values.map { value in
      switch value["_tag"] {
      case .string("keepalive"): .keepalive
      case .string("terminated"): .terminated
      case .string("payload"): .value(value["payload"] ?? .null)
      default: .value(value)
      }
    }
  case .string("Exit"):
    let exit = message["exit"]
    return exit?["_tag"] == .string("Success") ? [.success(exit?["value"] ?? .null)] : [.failure(ServiceFailure(exit?["cause"]?["error"]))]
  default: return []
  }
}

/// A subscription that outlives its connections: each new one begins with the current state.
/// It ends only when cancelled, when the service says why it can't go on, or on an answer that can't be
/// read. Failing to connect is waited out.
public func subscribe(retry: Duration = .seconds(1), open: @escaping @Sendable () async throws -> AsyncThrowingStream<String, Error>) -> AsyncThrowingStream<JSON, Error> {
  AsyncThrowingStream { output in
    let task = Task {
      do {
        while !Task.isCancelled {
          do {
            connection: for try await line in try await open() {
              for frame in try frames(line) {
                switch frame {
                case .value(let value): output.yield(value)
                case .keepalive: break
                case .terminated, .success: break connection
                case .failure(let failure): throw failure
                }
              }
            }
          } catch let error where !(error is ServiceFailure || error is DecodingError || error is CancellationError) {
            // The connection dropped or went silent, or the service is still starting.
          }
          try await Task.sleep(for: retry)
        }
        output.finish()
      } catch is CancellationError {
        output.finish()
      } catch {
        output.finish(throwing: error)
      }
    }
    output.onTermination = { _ in task.cancel() }
  }
}

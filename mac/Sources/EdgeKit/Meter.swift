import Foundation

/// A token count as it is read: 999, 4.2K, 32K, 1M.
public func tokens(_ count: Int) -> String {
  if count < 1000 { return "\(count)" }
  let (unit, suffix) = count < 999_950 ? (1000.0, "K") : (1_000_000.0, "M")
  let text = String(format: "%.1f", Double(count) / unit)
  return (text.hasSuffix(".0") ? String(text.dropLast(2)) : text) + suffix
}

/// How full the chat's context is. The service reports no limit until it knows the model's.
public struct ContextMeter: Equatable, Sendable {
  public let used: Int
  public let limit: Int?

  public init(used: Int, limit: Int?) {
    self.used = used
    self.limit = limit.flatMap { $0 > 0 ? $0 : nil }
  }

  public var fraction: Double { limit.map { min(1, Double(used) / Double($0)) } ?? 0 }
  public var label: String { limit.map { "\(tokens(used)) / \(tokens($0))" } ?? tokens(used) }
  public var percent: String? { limit.map { _ in "\(Int((fraction * 100).rounded()))%" } }
  public var free: String? { limit.map { tokens(max(0, $0 - used)) } }
}

/// macOS calls 2³⁰ bytes a GB when it speaks of memory.
public func memoryLabel(used: Double, total: Double) -> String {
  String(format: "%.1f / %.0f GB", used / 1_073_741_824, total / 1_073_741_824)
}

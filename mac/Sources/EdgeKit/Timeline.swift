import Foundation

// How a transcript is shown. A port of `packages/client-common/src/session/presentation.ts`.

public enum Tone: Sendable { case pending, running, done, error, stopped }

public struct ToolLine: Sendable {
  public let label: String, target: String?, path: String?, detail: String?, tone: Tone
}

public func fields(_ input: String) -> [String: Any] {
  (try? JSONSerialization.jsonObject(with: Data(input.utf8))) as? [String: Any] ?? [:]
}

public func baseName(_ path: String) -> String {
  path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? path
}

private func plural(_ count: Int, _ one: String, _ many: String? = nil) -> String {
  "\(count) \(count == 1 ? one : many ?? one + "s")"
}
private func quote(_ value: String) -> String { value.count > 40 ? "'\(value.prefix(40))…'" : "'\(value)'" }

public struct DiffLine: Equatable, Sendable {
  /// " " kept, "+" added, "-" removed.
  public let mark: Character, text: String
}

private struct Edit: Hashable { let old: String, new: String }

/// Rows are redrawn often, and comparing a large edit takes long, so recent answers are kept.
private final class Recall<Key: Hashable, Value>: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [Key: Value] = [:]
  private let limit: Int
  init(limit: Int) { self.limit = limit }
  func value(_ key: Key, _ make: () -> Value) -> Value {
    lock.lock()
    defer { lock.unlock() }
    if let value = kept[key] { return value }
    let value = make()
    if kept.count == limit { kept.removeAll() }
    kept[key] = value
    return value
  }
}
private let compared = Recall<Edit, [DiffLine]>(limit: 32)
/// A finished call never changes, so its line is made once.
private let finished = Recall<String, ToolLine>(limit: 512)

/// An edit as lines kept, removed and added: the longest common subsequence of old and new is kept.
public func editDiff(_ old: String, _ new: String) -> [DiffLine] {
  compared.value(Edit(old: old, new: new)) { difference(old, new) }
}

private func difference(_ old: String, _ new: String) -> [DiffLine] {
  let before = old.isEmpty ? [] : old.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
  let after = new.isEmpty ? [] : new.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
  // Too large to compare.
  if before.count * after.count > 4_000_000 {
    return before.map { DiffLine(mark: "-", text: $0) } + after.map { DiffLine(mark: "+", text: $0) }
  }
  var kept = [[Int32]](repeating: [Int32](repeating: 0, count: after.count + 1), count: before.count + 1)
  for i in stride(from: before.count - 1, through: 0, by: -1) {
    for j in stride(from: after.count - 1, through: 0, by: -1) {
      kept[i][j] = before[i] == after[j] ? kept[i + 1][j + 1] + 1 : max(kept[i + 1][j], kept[i][j + 1])
    }
  }
  var lines: [DiffLine] = [], i = 0, j = 0
  while i < before.count || j < after.count {
    if i < before.count && j < after.count && before[i] == after[j] {
      lines.append(DiffLine(mark: " ", text: before[i])); i += 1; j += 1
    } else if i < before.count && (j == after.count || kept[i + 1][j] >= kept[i][j + 1]) {
      lines.append(DiffLine(mark: "-", text: before[i])); i += 1
    } else {
      lines.append(DiffLine(mark: "+", text: after[j])); j += 1
    }
  }
  return lines
}

/// Output as it was printed: each state of a line redrawn with a carriage return on a line of its own.
public func printedOutput(_ text: String) -> String {
  // Swift reads "\r\n" as one character, so this works on the scalars.
  var out = String.UnicodeScalarView(), returns = false
  for scalar in text.unicodeScalars {
    if scalar == "\r" { returns = true; continue }
    if returns {
      if scalar != "\n" && !out.isEmpty && out.last != "\n" { out.append("\n") }
      returns = false
    }
    out.append(scalar)
  }
  return String(out)
}

public func tone(of call: ToolCall) -> Tone {
  guard let end = call.end else { return call.started == nil ? .pending : .running }
  switch end.outcome {
  case .completed: return .done
  case .failed: return .error
  case .interrupted: return .stopped
  }
}

/// A turn's working time: "45s", "1m 15s", then "2h 5m".
public func duration(_ ms: Double) -> String {
  let total = max(0, Int(ms / 1000))
  if total < 60 { return "\(total)s" }
  if total < 3600 { return "\(total / 60)m \(total % 60)s" }
  return "\(total / 3600)h \(total % 3600 / 60)m"
}

public func commandDuration(_ ms: Double) -> String {
  let rounded = max(0, ms.rounded())
  if rounded < 1000 { return "\(Int(rounded))ms" }
  let seconds = rounded / 1000
  return seconds == seconds.rounded() ? "\(Int(seconds))s" : String(format: "%.1fs", seconds)
}

/// Whether a call was cut off before it started.
public func notRun(_ call: ToolCall) -> Bool {
  if case .interrupted = call.end?.outcome { return call.started == nil }
  return false
}

public func toolLine(_ call: ToolCall) -> ToolLine {
  call.end == nil ? made(call) : finished.value(call.id) { made(call) }
}

private func made(_ call: ToolCall) -> ToolLine {
  let tone = tone(of: call), input = fields(call.input), done = tone == .done
  let details = call.end?.outcome.details
  var failure: String?
  if case .failed(let message, _, _) = call.end?.outcome { failure = message }
  func line(_ label: String, _ target: String? = nil, path: String? = nil, detail: String? = nil) -> ToolLine {
    // A call cut off reads as stopped, whatever it was doing, or as not run if it never started.
    ToolLine(label: tone == .stopped ? (notRun(call) ? "Not run" : "Stopped") : label,
      target: target, path: path, detail: detail ?? failure, tone: tone)
  }
  let failed = tone == .error
  func text(_ key: String) -> String? { input[key] as? String }
  var change: FileChange?
  if case .fileChange(let changes) = details { change = changes.first }
  switch call.name {
  case "read":
    var path = text("path"), listing = false
    if case .fileRead(let read) = details { path = read.path; listing = read.kind == "directory" }
    return line(done ? (listing ? "Listed" : "Read") : failed ? "Couldn't read" : "Reading", path.map(baseName), path: path)
  case "write":
    let path = change?.path ?? text("path")
    let lines = change?.lines.map { " (\(plural($0, "line")))" } ?? ""
    return line(done ? (change?.type == "create" ? "Created" : "Wrote") : failed ? "Couldn't write" : "Writing",
      path.map { baseName($0) + (done ? lines : "") }, path: path)
  case "edit":
    let path = change?.path ?? text("path")
    var delta = ""
    if change != nil, let before = change?.before ?? text("oldString"), let after = change?.after ?? text("newString") {
      let lines = editDiff(before, after)
      delta = " +\(lines.filter { $0.mark == "+" }.count) −\(lines.filter { $0.mark == "-" }.count)"
    }
    return line(done ? "Edited" : failed ? "Edit failed" : "Editing", path.map { baseName($0) + delta }, path: path)
  case "glob":
    let pattern = text("pattern") ?? ""
    if case .search(let search) = details {
      return line(search.matches == 0 ? "Found no files" : "Found \(plural(search.matches, "file"))\(search.truncated ? "+" : "")", "matching \(pattern)")
    }
    return line(failed ? "Couldn't search for" : "Finding", "files matching \(pattern)")
  case "grep":
    let pattern = text("pattern") ?? ""
    if case .search(let search) = details {
      let found = search.matches == 0 ? "no matches"
        : search.files.map { "\(plural(search.matches, "match", "matches")) in \(plural($0, "file"))" }
          ?? "\(plural(search.matches, "match", "matches"))\(search.truncated ? "+" : "")"
      return line("Searched \(quote(pattern))", found)
    }
    return line(failed ? "Couldn't search" : "Searching", quote(pattern))
  case "shell":
    var detail: String?
    if case .command(let command) = details {
      if command.timedOut { detail = command.timeoutMs.map { "timed out after \(commandDuration($0))" } ?? "timed out" }
      else if let exit = command.exitCode, exit != 0 { detail = "exit code \(exit)" }
      else if let signal = command.signal { detail = "signal \(signal)" }
    }
    let first = (text("command") ?? "").split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init)
    return line(done ? "Ran" : failed ? "Couldn't run" : "Running", first, detail: detail)
  case "skill":
    return line(done ? "Used the skill" : failed ? "Couldn't use the skill" : "Starting the skill", text("name") ?? "")
  default:
    return line(done ? "Used \(call.name)" : failed ? "\(call.name) failed" : "Using \(call.name)")
  }
}

/// A finished row's calls counted by kind, in the order they first appear.
public func blockSummary(_ calls: [ToolCall]) -> String {
  let words = ["read": ("Read", "file"), "write": ("Wrote", "file"), "edit": ("Edited", "file"),
    "glob": ("Searched for files", ""), "grep": ("Searched files", ""), "shell": ("Ran", "command"), "skill": ("Used", "skill")]
  var order: [String] = [], counts: [String: Int] = [:]
  for call in calls where !notRun(call) {
    let kind = words[call.name] == nil ? "other" : call.name
    if counts[kind] == nil { order.append(kind) }
    counts[kind, default: 0] += 1
  }
  let parts = order.enumerated().map { index, kind in
    let (first, noun) = words[kind] ?? ("Used", "tool"), count = counts[kind]!
    let verb = index == 0 ? first : first.lowercased()
    return noun.isEmpty ? "\(verb) \(count == 1 ? "once" : "\(count) times")" : "\(verb) \(plural(count, noun))"
  }
  let skipped = calls.filter(notRun).count
  if skipped == 0 { return parts.joined(separator: ", ") }
  return parts.isEmpty ? "\(plural(skipped, "call")) not run" : "\(parts.joined(separator: ", ")), \(skipped) not run"
}

public enum BlockItem: Identifiable, Sendable {
  case call(ToolCall)
  case thought(id: String, text: String, active: Bool, started: Double, ended: Double?)
  public var id: String {
    switch self {
    case .call(let call): call.id
    case .thought(let id, _, _, _, _): id
    }
  }
}

public struct Item: Identifiable, Sendable {
  public enum Content: Sendable {
    case user(UserEntry)
    case text(String, streaming: Bool)
    case activity([BlockItem], [ToolCall], running: Bool)
    case turnEnd(steps: [StepEntry], text: String, started: Double, ended: Double?)
    case notice(Notice)
    case compaction(CompactionEntry)
    case modelSwitched(ModelSwitched)
    case failure(headline: String, detail: String)
  }
  public let id: String
  public var content: Content
}

public func failureHeadline(_ failure: ModelFailure) -> String {
  switch failure.type {
  case "model_unavailable": "The model couldn’t load."
  case "context_exceeded": "The conversation is longer than the model’s context."
  case "rate_limit": "The model is temporarily rate limited."
  case "auth": "Authentication with the model provider failed."
  case "transport": "Edge couldn’t reach the inference service."
  case "invalid_request": failure.message
  case "invalid_response": "The model’s reply couldn’t be read."
  default: "The model stopped with an error."
  }
}

public func noticeText(_ notice: Notice) -> String {
  switch notice.kind {
  case "stopped": return "Stopped"
  case "closed": return "Stopped when Edge closed. Send a message to continue."
  case "tool_limit":
    let limit = notice.toolCallLimit ?? 100
    return "Paused after \(limit) tool \(limit == 1 ? "call" : "calls"). Send a message to continue."
  case "compaction_failed":
    return "This conversation no longer fits in the model’s context and could not be summarized. Start a new conversation to continue."
  default: return "The model could not finish this turn."
  }
}

/// User messages, the agent's text, and activity: everything it does between two pieces of text is one
/// row. Every turn ends with a footer, still open while the turn runs.
public func timeline(_ entries: [Entry], live: Live, running: Bool) -> [Item] {
  var items: [Item] = []
  var block: (id: String, items: [BlockItem], calls: [ToolCall])?
  var turnSteps: [StepEntry] = [], turnText: [String] = [], turnStarted: Double?

  func closeBlock() {
    guard let open = block else { return }
    items.append(Item(id: open.id, content: .activity(open.items, open.calls, running: open.calls.contains { $0.end == nil })))
    block = nil
  }
  func closeTurn(open: Bool) {
    guard let first = turnSteps.first, let last = turnSteps.last else { return }
    closeBlock()
    if open, let latest = items.last, case .activity(let row, let calls, _) = latest.content {
      items[items.count - 1].content = .activity(row, calls, running: true)
    }
    items.append(Item(id: "end:\(first.turnId)", content: .turnEnd(
      steps: turnSteps, text: turnText.joined(separator: "\n\n"), started: turnStarted ?? first.started,
      ended: open ? nil : last.end?.time ?? last.started)))
    (turnSteps, turnText, turnStarted) = ([], [], nil)
  }

  for (index, entry) in entries.enumerated() {
    switch entry {
    case .user(let user):
      // A message delivered between a turn's steps sits inside that turn rather than ending it.
      let next = entries[(index + 1)...].lazy.compactMap { if case .step(let step) = $0 { step } else { nil as StepEntry? } }.first
      if let first = turnSteps.first, next?.turnId == first.turnId { closeBlock() }
      else { closeTurn(open: false); turnStarted = user.time }
      items.append(Item(id: user.id, content: .user(user)))

    case .step(let step):
      if let first = turnSteps.first, first.turnId != step.turnId { closeTurn(open: false) }
      turnSteps.append(step)
      let isLive = step.id == live.stepId && step.end == nil
      // A failed step's partial output is left out, or a retried request shows the same thought again.
      var failure: ModelFailure?
      if case .failed(let reason) = step.end?.outcome { failure = reason }
      var pieces = (failure == nil ? step.parts : []).map { (part: $0, active: false) }
      let reasoning = isLive ? live.reasoning.joined() : "", text = isLive ? live.text.joined() : ""
      if !reasoning.isEmpty {
        if let last = pieces.last, last.part.kind == .reasoning {
          pieces[pieces.count - 1] = (OutputPart(kind: .reasoning, text: last.part.text + reasoning, time: last.part.time), true)
        } else {
          let started = live.reasoningStarted ?? step.started
          pieces.append((OutputPart(kind: .reasoning, text: reasoning, time: TimeSpan(started: started, ended: started)), true))
        }
      }
      if !text.isEmpty {
        if let last = pieces.last, last.part.kind == .text {
          pieces[pieces.count - 1].part = OutputPart(kind: .text, text: last.part.text + text, time: last.part.time)
        } else {
          pieces.append((OutputPart(kind: .text, text: text, time: TimeSpan(started: step.started, ended: step.started)), true))
        }
      }
      for (i, piece) in pieces.enumerated() {
        if piece.part.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
        let id = "\(step.id):\(i)"
        if piece.part.kind == .text {
          closeBlock()
          items.append(Item(id: id, content: .text(piece.part.text, streaming: isLive)))
          turnText.append(piece.part.text)
          continue
        }
        if block == nil { block = ("block:\(id)", [], []) }
        let active = piece.active && isLive
        block!.items.append(.thought(id: id, text: piece.part.text, active: active, started: piece.part.time.started, ended: active ? nil : piece.part.time.ended))
      }
      for call in step.toolCalls {
        if block == nil { block = ("block:\(step.id):calls", [], []) }
        block!.items.append(.call(call))
        block!.calls.append(call)
      }
      if let failure {
        let later = entries[(index + 1)...].first { switch $0 { case .step, .notice, .user: true; default: false } }
        var show = later == nil
        if case .notice = later { show = true }
        if show {
          closeBlock()
          items.append(Item(id: "failure:\(step.id)", content: .failure(headline: failureHeadline(failure), detail: failure.message)))
        }
      }

    case .notice(let notice):
      closeBlock()
      if notice.kind == "failed", case .failure = items.last?.content { continue }
      items.append(Item(id: "notice:\(index)", content: .notice(notice)))

    case .compaction(let compaction):
      closeBlock()
      items.append(Item(id: compaction.id, content: .compaction(compaction)))

    case .modelSwitched(let switched):
      closeTurn(open: false)
      items.append(Item(id: "switch:\(index)", content: .modelSwitched(switched)))
    }
  }
  closeTurn(open: running)
  closeBlock()
  // A turn asked for but not yet begun still counts its time from the message.
  if running, let latest = items.last, case .user(let user) = latest.content {
    items.append(Item(id: "end:\(latest.id)", content: .turnEnd(steps: [], text: "", started: user.time, ended: nil)))
  }
  return items
}

public func thoughtLabel(_ ms: Double, active: Bool) -> String {
  if active { return ms < 1000 ? "Thinking" : "Thinking for \(duration(ms))" }
  return ms < 1000 ? "Thought for <1s" : "Thought for \(duration(ms))"
}

/// A finished activity row in a few words.
public func activitySummary(_ items: [BlockItem], _ calls: [ToolCall]) -> String {
  if calls.isEmpty {
    let thought = items.reduce(0.0) { sum, item in
      if case .thought(_, _, _, let started, let ended) = item { return sum + (ended ?? started) - started }
      return sum
    }
    return thoughtLabel(thought, active: false)
  }
  if calls.count == 1 {
    let line = toolLine(calls[0])
    return line.target.map { "\(line.label) \($0)" } ?? line.label
  }
  return blockSummary(calls)
}

/// Each step's tokens against its own measured time, so tool time is in neither rate.
public func turnMetrics(_ steps: [StepEntry]) -> (prefill: Double?, decode: Double?) {
  var prefillTokens = 0, prefillMs = 0.0, responses = 0, output = 0, decodeMs = 0.0
  for step in steps {
    guard let usage = step.end?.usage, let timings = step.end?.timings else { continue }
    if let ms = timings.prefillMs, ms > 0 { prefillTokens += usage.inputTokens - (usage.cachedTokens ?? 0); prefillMs += ms }
    if let ms = timings.decodeMs, ms > 0 { responses += 1; output += usage.outputTokens; decodeMs += ms }
  }
  // Each response's first token comes from its prompt's pass, so decode made the rest.
  return (prefillMs > 0 ? Double(prefillTokens) / prefillMs * 1000 : nil,
    decodeMs > 0 && output > responses ? Double(output - responses) / decodeMs * 1000 : nil)
}

public struct Status: Equatable, Sendable {
  public let title: String, detail: String
  public init(title: String, detail: String) { (self.title, self.detail) = (title, detail) }
}

/// What a running turn is waiting on. None while text, thinking or a tool shows in the transcript.
/// The words are those of `web/src/components/chat/activity.tsx`.
public func status(_ live: Live, now: Double) -> Status? {
  func make(_ title: String, _ details: String...) -> Status {
    Status(title: title, detail: details.filter { !$0.isEmpty }.joined(separator: " · "))
  }
  func count(_ value: Int) -> String { value.formatted() }
  let progress = live.phase?.progress
  var read: [String] = []
  if progress?.type == "prefill", let done = progress?.completedTokens, let total = progress?.totalTokens, total > 0 {
    read = ["\(min(100, done * 100 / total))%", "\(count(done)) / \(count(total)) tokens", "\(count(progress?.cachedTokens ?? 0)) cached"]
  }
  if live.compacting {
    return make("Compacting conversation", (["Summarizing earlier messages to make room"] + read).joined(separator: " · "))
  }
  if let at = live.retryAt, at > now { return make("Retrying", "in \(max(1, Int(((at - now) / 1000).rounded(.up)))) s") }
  guard live.stepId != nil, let phase = live.phase else { return make("Working") }
  switch phase.phase.type {
  case "queued": return make("Waiting for inference", "Awaiting execution")
  case "preparing": return make("Preparing prompt", "Preparing conversation")
  case "prefill": return make("Processing prompt", read.joined(separator: " · "))
  case "model_loading":
    let stages = [
      "queued": ("Waiting for model", "Awaiting model availability"),
      "preparing": ("Preparing model", "Planning device execution"),
      "compiling": ("Compiling kernels", "Building kernels for this device (one-time, usually under 1 min)"),
      "optimizing": ("Optimizing model", "Optimizing kernels for this device"),
      "initializing": ("Loading kernels", "Preparing execution graph"),
      "loading_weights": ("Loading model", "Importing weights"),
      "finalizing": ("Finalizing model", "Preparing model for inference"),
    ]
    let (title, detail) = stages[phase.phase.stage ?? ""] ?? ("Loading model", "")
    var loaded = ""
    if case .number(let done)? = progress?.details?["completed_bytes"], case .number(let total)? = progress?.details?["total_bytes"], total > 0 {
      loaded = String(format: "%d%% · %.1f / %.1f GB", min(100, Int(done / total * 100)), done / 1_073_741_824, total / 1_073_741_824)
    }
    return make(title, detail, loaded)
  default: return nil
  }
}

/// Command or file output as it can be shown: as printed, without terminal colors, and short enough to draw.
public func shownOutput(_ text: String) -> String {
  // Cut before cleaning, so a huge output costs no more than a large one.
  let cut = text.utf8.count > 200_000
  var clean = printedOutput(cut ? String(decoding: Array(text.utf8.suffix(200_000)), as: UTF8.self) : text)
  // The pattern of `packages/agent/src/tools/text.ts`: a terminal link ends with ESC \, not only BEL.
  clean = clean.replacing(#/\x{1B}(\[[0-?]*[ -\/]*[@-~]|\][^\x{07}\x{1B}]*(\x{07}|\x{1B}\\)|[@-_])/#, with: "")
  if cut || clean.count > 100_000 { clean = "[earlier output not shown]\n" + String(clean.suffix(100_000)) }
  let lines = clean.split(separator: "\n", omittingEmptySubsequences: false)
  if lines.count <= 2000 { return clean }
  return "[\(lines.count - 2000) earlier lines not shown]\n" + lines.suffix(2000).joined(separator: "\n")
}

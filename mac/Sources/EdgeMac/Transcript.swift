import AppKit
import EdgeKit
import SwiftUI

func copyText(_ text: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(text, forType: .string)
}

private func inline(_ text: String) -> AttributedString {
  (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
}

/// A block of text that a person can select, boxed.
private struct Mono: View {
  let text: String
  var body: some View {
    Text(text).font(mono(12)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
      .padding(10).background(wash, in: RoundedRectangle(cornerRadius: 8))
  }
}

struct Markdown: View {
  let text: String
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Array(blocks(text).enumerated()), id: \.offset) { _, block in
        switch block {
        case .paragraph(let text): Text(inline(text)).font(serif(18))
        case .heading(let level, let text): Text(inline(text)).font(serif(level < 3 ? 24 : 20)).padding(.top, 4)
        case .item(let depth, let marker, let text):
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(marker).font(mono(12)).foregroundStyle(quiet)
            Text(inline(text)).font(serif(18))
          }.padding(.leading, CGFloat(depth) * 20)
        case .quote(let text):
          Text(inline(text)).font(serif(18, italic: true)).foregroundStyle(quiet).padding(.leading, 14)
            .overlay(alignment: .leading) { line.frame(width: 2) }
        case .code(let language, let code):
          VStack(alignment: .leading, spacing: 0) {
            HStack {
              Text(language.isEmpty ? "code" : language).font(mono(11)).foregroundStyle(quiet)
              Spacer()
              Button("Copy") { copyText(code) }.buttonStyle(.plain).font(.system(size: 12, weight: .semibold))
            }.padding(.horizontal, 12).padding(.vertical, 6)
            line.frame(height: 1)
            ScrollView(.horizontal) { Text(code).font(mono(12)).textSelection(.enabled).fixedSize().padding(12) }
          }.overlay(RoundedRectangle(cornerRadius: 8).stroke(line))
        case .table(let text): Mono(text: text)
        case .rule: line.frame(height: 1)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    // A reply may link anywhere; only the web is opened from here.
    .environment(\.openURL, OpenURLAction { ["http", "https"].contains($0.scheme?.lowercased()) ? .systemAction : .discarded })
  }
}

/// A row that opens to show more.
private struct Disclosure<Label: View, Detail: View>: View {
  @ObservedObject var chat: ChatStore
  let id: String
  @ViewBuilder let label: () -> Label
  @ViewBuilder let detail: () -> Detail
  var body: some View {
    let open = chat.opened.contains(id)
    VStack(alignment: .leading, spacing: 8) {
      Button { chat.toggle(id) } label: {
        HStack(spacing: 8) {
          Text(open ? "▾" : "▸").font(mono(11)).foregroundStyle(quiet)
          label()
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      if open { detail().padding(.leading, 18) }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct ToolRow: View {
  @ObservedObject var chat: ChatStore
  let call: ToolCall

  var body: some View {
    let summary = toolLine(call)
    Disclosure(chat: chat, id: call.id) {
      Text(summary.label).font(.system(size: 13, weight: .semibold))
      Text(summary.target ?? "").font(mono(12)).lineLimit(1).truncationMode(.middle)
      if let detail = summary.detail { Text(detail).font(mono(11)).foregroundStyle(summary.tone == .error ? .red : quiet).lineLimit(1) }
    } detail: {
      VStack(alignment: .leading, spacing: 8) {
        if call.name == "shell" { Mono(text: shownOutput(fields(call.input)["command"] as? String ?? call.input)) }
        changes
        result
        if let output = chat.view?.live.toolOutput, output.callId == call.id { Mono(text: shownOutput(output.tail)) }
      }
    }.help(summary.path ?? "")
  }

  @ViewBuilder private var changes: some View {
    if case .fileChange(let changes) = call.end?.outcome.details {
      ForEach(Array(changes.enumerated()), id: \.offset) { index, change in
        // A plain edit or write keeps its text in the call's input rather than in the details.
        let input = index == 0 ? fields(call.input) : [:]
        let lines = editDiff(change.before ?? input["oldString"] as? String ?? "",
          change.after ?? input["newString"] as? String ?? input["content"] as? String ?? "")
        VStack(alignment: .leading, spacing: 0) {
          ForEach(Array(lines.prefix(500).enumerated()), id: \.offset) { _, diff in
            Text("\(String(diff.mark)) \(String(diff.text.prefix(2000)))").font(mono(12))
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(diff.mark == "+" ? signal.opacity(0.14) : diff.mark == "-" ? Color.red.opacity(0.12) : .clear)
          }
          if lines.count > 500 { Text("[\(lines.count - 500) more lines]").font(mono(11)).foregroundStyle(quiet) }
        }.textSelection(.enabled).padding(10).background(wash, in: RoundedRectangle(cornerRadius: 8))
      }
    }
  }

  @ViewBuilder private var result: some View {
    let content: [Content] = switch call.end?.outcome {
    case .completed(let content, _): content
    case .failed(_, let content, _), .interrupted(let content, _): content ?? []
    case nil: []
    }
    // An edit's result repeats what the lines above already show.
    let changed = if case .fileChange = call.end?.outcome.details { true } else { false }
    if case .failed(let message, _, _) = call.end?.outcome, content.isEmpty { Mono(text: shownOutput(message)) }
    if !changed {
      ForEach(Array(content.enumerated()), id: \.offset) { _, part in
        switch part {
        case .text(let text, let saved):
          if let saved, let page = chat.pages[saved.id] {
            Mono(text: shownOutput(page.text))
            HStack(spacing: 12) {
              Text("Lines \(page.offset + 1)–\(min(page.offset + 500, page.total)) of \(page.total)").font(mono(11)).foregroundStyle(quiet)
              Button("Previous") { chat.readOutput(saved.id, at: max(0, page.offset - 500)) }.disabled(page.offset == 0)
              Button("Next") { chat.readOutput(saved.id, at: page.offset + 500) }.disabled(page.offset + 500 >= page.total)
            }
          } else {
            Mono(text: shownOutput(text))
            if let saved { Button("Show full output") { chat.readOutput(saved.id, at: 0) } }
          }
        case .file(let file): Text(file.name ?? file.id).font(mono(12))
        }
      }
    }
  }
}

private struct ActivityRow: View {
  @ObservedObject var chat: ChatStore
  let id: String
  let items: [BlockItem]
  let calls: [ToolCall]
  let running: Bool

  var body: some View {
    if items.count == 1, case .call(let call) = items[0] {
      ToolRow(chat: chat, call: call)
    } else {
      Disclosure(chat: chat, id: id) {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(running ? signal : quiet).lineLimit(1)
      } detail: {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(items) { item in
            switch item {
            case .call(let call): ToolRow(chat: chat, call: call)
            case .thought(let id, let text, let active, let started, let ended):
              Disclosure(chat: chat, id: id) {
                Text(active ? "Thinking" : thoughtLabel((ended ?? started) - started, active: false)).font(.system(size: 13))
              } detail: {
                Text(text).font(serif(16, italic: true)).foregroundStyle(quiet).textSelection(.enabled)
              }
            }
          }
        }
      }
    }
  }

  private var title: String {
    if running, let last = items.last {
      switch last {
      case .thought: return "Thinking"
      case .call(let call):
        let summary = toolLine(call)
        if summary.tone == .error { return "Working" }
        if call.name == "shell" { return "Running command" }
        return [summary.label, summary.target].compactMap { $0 }.joined(separator: " ")
      }
    }
    if calls.isEmpty { return activitySummary(items, calls) }
    // The whole interval, gaps included, without counting parallel calls twice.
    let spans = items.map { item -> (Double?, Double?) in
      switch item {
      case .call(let call): (call.started, call.end?.time)
      case .thought(_, _, _, let started, let ended): (started, ended)
      }
    }
    guard let start = spans.compactMap(\.0).min(), let end = spans.compactMap(\.1).max(), start <= end else { return "Activity" }
    return "Worked for " + (end - start < 1000 ? "<1s" : duration(end - start))
  }
}

struct Transcript: View {
  @ObservedObject var chat: ChatStore
  let view: SessionView
  let modelName: (String) -> String

  var body: some View {
    let items = timeline(view.transcript.entries, live: view.live, running: view.session.running)
    LazyVStack(alignment: .leading, spacing: 18) {
      ForEach(items) { item in row(item, openRow: openRow(items)) }
    }
  }

  /// Whether the last activity already shows what the turn is doing.
  private func openRow(_ items: [Item]) -> Bool {
    items.contains {
      if case .activity(let row, _, true) = $0.content {
        let waiting = view.live.retryAt != nil || (view.live.phase.map { $0.phase.type != "generating" } ?? false)
        return !waiting || row.contains {
          if case .call(let call) = $0 { return call.end == nil }
          if case .thought(_, _, let active, _, _) = $0 { return active }
          return false
        }
      }
      return false
    }
  }

  @ViewBuilder private func row(_ item: Item, openRow: Bool) -> some View {
    switch item.content {
    case .user(let user):
      VStack(alignment: .trailing, spacing: 6) {
        ForEach(Array(user.parts.enumerated()), id: \.offset) { _, part in
          if case .file(let name) = part { Text(name).font(mono(11)).foregroundStyle(quiet) }
        }
        if !composed(user.parts).isEmpty {
          Text(composed(user.parts)).font(.system(size: 14)).lineSpacing(3).textSelection(.enabled)
            .padding(.horizontal, 16).padding(.vertical, 12).background(wash, in: RoundedRectangle(cornerRadius: 14))
            .contextMenu { Button("Copy message") { copyText(composed(user.parts)) } }
        }
      }.frame(maxWidth: 620, alignment: .trailing).frame(maxWidth: .infinity, alignment: .trailing)
    case .text(let text, _): Markdown(text: text)
    case .activity(let items, let calls, let running): ActivityRow(chat: chat, id: item.id, items: items, calls: calls, running: running && openRow)
    case .turnEnd(let steps, let text, let started, let ended):
      if let ended {
        HStack(spacing: 10) {
          let speed = turnMetrics(steps)
          Text("Worked for \(duration(ended - started))")
          Text(Date(timeIntervalSince1970: ended / 1000), style: .time)
          if let prefill = speed.prefill { Text("· Prefill \(Int(prefill.rounded()).formatted()) tok/s") }
          if let decode = speed.decode { Text("· Decode \(Int(decode.rounded()).formatted()) tok/s") }
          if !text.isEmpty { Button("Copy") { copyText(text) }.buttonStyle(.plain).foregroundStyle(ink) }
        }.font(mono(11)).foregroundStyle(quiet)
      } else if !openRow {
        TimelineView(.periodic(from: .now, by: 1)) { clock in
          let now = clock.date.timeIntervalSince1970 * 1000
          if let waiting = status(view.live, now: now) {
            HStack(spacing: 10) {
              Text(waiting.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(signal)
              Text(waiting.detail)
              Text(duration(now - started))
            }.font(mono(11)).foregroundStyle(quiet)
          }
        }
      }
    case .notice(let notice): Text(noticeText(notice)).font(serif(16, italic: true)).foregroundStyle(quiet)
    case .compaction(let compaction):
      if let end = compaction.end {
        divider(end.outcome.type == "completed" ? "Earlier conversation summarized"
          : end.outcome.type == "interrupted" ? "Stopped summarizing" : "Couldn't summarize the earlier conversation")
      }
    case .modelSwitched(let switched): divider("Switched to \(modelName(switched.model))")
    case .failure(let headline, let detail):
      Disclosure(chat: chat, id: item.id) {
        Text(headline).font(.system(size: 13, weight: .semibold)).foregroundStyle(.red)
      } detail: {
        Mono(text: shownOutput(detail))
      }
    }
  }

  private func divider(_ text: String) -> some View {
    HStack(spacing: 12) { line.frame(height: 1); Text(text).font(mono(11)).foregroundStyle(quiet).fixedSize(); line.frame(height: 1) }
  }
}

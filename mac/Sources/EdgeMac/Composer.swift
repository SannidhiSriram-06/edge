import AppKit
import EdgeKit
import SwiftUI

private let modes: [(mode: Mode, label: String, description: String)] = [
  (.full, "Full access", "Read and change files in any folder and run shell commands."),
  (.readOnly, "Read only", "Read and search files in any folder. No file changes or shell commands."),
]

struct Composer: View {
  @ObservedObject var chat: ChatStore
  @ObservedObject var composing: Composing

  init(chat: ChatStore) {
    (self.chat, composing) = (chat, chat.composing)
  }

  private var draft: String { composing.drafts[chat.sessionID] }

  var body: some View {
    VStack(spacing: 10) {
      ForEach(chat.view?.transcript.pending ?? []) { message in
        HStack(spacing: 12) {
          Text(composed(message.parts).replacingOccurrences(of: "\n", with: " ")).font(.system(size: 13)).lineLimit(1)
          Spacer()
          if chat.running { Button("Send now") { chat.sendNow(message.id) } }
          // Editing would return only its words, so a message with files stays queued.
          Button("Edit") { chat.edit(message.id) }.disabled(leftBehind([message.parts]) != nil)
            .help(leftBehind([message.parts]) == nil ? "" : "This message has attachments, which can't be edited here.")
        }.padding(.horizontal, 14).padding(.vertical, 8).background(wash, in: RoundedRectangle(cornerRadius: 8))
      }
      box
    }.frame(maxWidth: 760)
  }

  private var box: some View {
    VStack(spacing: 0) {
      TextField("Ask Edge to do something…", text: $composing.drafts[chat.sessionID], axis: .vertical)
        .textFieldStyle(.plain).font(serif(20, italic: draft.isEmpty)).lineLimit(1...8)
        .padding(.horizontal, 24).padding(.top, 22).frame(minHeight: 96, alignment: .topLeading)
        .onKeyPress(keys: [.return]) { press in
          // While an input method is composing, Return confirms its text.
          if (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() == true { return .ignored }
          // Shift-Return starts a line; Return sends.
          if press.modifiers.contains(.shift) {
            (NSApp.keyWindow?.firstResponder as? NSTextView)?.insertNewlineIgnoringFieldEditor(nil)
          } else {
            chat.send()
          }
          return .handled
        }
      line.frame(height: 1)
      HStack(spacing: 18) {
        menu(modelLabel(chat.selected?.name, available: chat.models.count)) {
          ForEach(chat.models) { model in Button(model.name) { chat.setModel(model.id) } }
        }
        if let selected = chat.selected, let reasoning = chat.reasoning {
          menu(reasoning == "none" ? "Thinking off" : "Thinking \(reasoning)") {
            ForEach(selected.efforts.filter { !selected.mandatory || ($0 != "none" && $0 != "off") }, id: \.self) { level in
              Button(level == "none" || level == "off" ? "Off" : level.capitalized) { chat.setEffort(level) }
            }
          }
        }
        menu(modes.first { $0.mode == chat.mode }!.label) {
          ForEach(modes, id: \.mode) { option in
            Button { chat.setMode(option.mode) } label: { Text(option.label); Text(option.description) }
          }
        }
        Spacer()
        if let context = chat.view?.context {
          Text(context.limit.map { "\(short(context.used)) / \(short($0))" } ?? short(context.used)).font(mono(11)).foregroundStyle(quiet).help("Context used")
        }
        // While a turn runs, typing turns Stop back into Send, which queues the message.
        let stops = chat.running && draft.isEmpty
        Button { stops ? chat.stop() : chat.send() } label: {
          Text(stops ? "■" : "↑").font(.system(size: 20)).foregroundStyle(onSignal)
            .frame(width: 44, height: 44).background(signal, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).disabled(!stops && !chat.canSend(draft)).accessibilityLabel(stops ? "Stop" : "Send")
      }.padding(.vertical, 10).padding(.leading, 20).padding(.trailing, 12)
    }
    .background(RoundedRectangle(cornerRadius: 14).fill(paper))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(ink))
    .background(RoundedRectangle(cornerRadius: 14).fill(line).offset(x: 6, y: 6))
  }

  private func menu(_ title: String, @ViewBuilder _ items: () -> some View) -> some View {
    Menu(content: items) { Text(title).font(mono(12)).lineLimit(1) }.menuStyle(.borderlessButton).fixedSize()
  }

  private func short(_ tokens: Int) -> String { tokens < 1000 ? "\(tokens)" : "\(tokens / 1000)k" }
}

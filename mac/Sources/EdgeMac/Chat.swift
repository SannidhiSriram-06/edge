import SwiftUI

struct ChatScreen: View {
  @ObservedObject var store: Store

  var body: some View {
    if store.messages.isEmpty {
      VStack(spacing: 0) {
        Spacer(minLength: 20)
        Eyebrow(text: "Local models, on your machine")
        VStack(spacing: 0) {
          Text("What would you like to work on")
          Text("in \(Text("Home").font(serif(52, italic: true)).foregroundStyle(signal).underline())?")
        }.font(serif(52)).padding(.top, 18)
        composer.padding(.top, 44)
        memory.padding(.top, 56)
        Spacer(minLength: 20)
        Spacer(minLength: 20)
      }.padding(.horizontal, 32)
    } else {
      VStack(spacing: 0) {
        ScrollViewReader { scroll in
          ScrollView {
            VStack(alignment: .leading, spacing: 20) {
              ForEach(store.messages) { message in
                VStack(alignment: .leading, spacing: 6) {
                  Eyebrow(text: message.role == "user" ? "You" : "Edge")
                  Text(rendered(message.text)).font(serif(18)).textSelection(.enabled)
                }.id(message.id)
              }
            }.frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity).padding(32)
          }
          .onChange(of: store.messages.last?.text) { _, _ in scroll.scrollTo(store.messages.last?.id, anchor: .bottom) }
        }
        composer.padding(.horizontal, 32).padding(.bottom, 20)
      }.padding(.top, 20)
    }
  }

  /// Inline Markdown, without the tags a small model sometimes writes around its reasoning.
  private func rendered(_ text: String) -> AttributedString {
    let clean = text.replacingOccurrences(of: "<think>", with: "").replacingOccurrences(of: "</think>", with: "")
    if clean.isEmpty { return "…" }
    return (try? AttributedString(markdown: clean, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(clean)
  }

  private var composer: some View {
    VStack(spacing: 0) {
      TextField("Ask Edge to do something…", text: $store.draft, axis: .vertical)
        .textFieldStyle(.plain).font(serif(20, italic: store.draft.isEmpty)).lineLimit(1...4)
        .padding(.horizontal, 24).padding(.top, 22).frame(minHeight: 96, alignment: .topLeading)
        .onSubmit(send)
      line.frame(height: 1)
      HStack(spacing: 20) {
        Menu {
          ForEach(store.installed) { model in Button("\(model.name) \(model.variant)") { store.choose(model.id) } }
        } label: {
          Text(store.current.map { "\($0.name) \($0.variant)" } ?? "No model downloaded").font(mono(12))
        }.menuStyle(.borderlessButton).fixedSize()
        Spacer()
        Button(action: store.replying ? store.stopReply : send) {
          Text(store.replying ? "■" : "↑").font(.system(size: 20)).foregroundStyle(onSignal)
            .frame(width: 44, height: 44).background(signal, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).disabled(store.current == nil).accessibilityLabel(store.replying ? "Stop" : "Send")
      }.padding(.vertical, 10).padding(.leading, 20).padding(.trailing, 12)
    }
    .frame(maxWidth: 760)
    .background(RoundedRectangle(cornerRadius: 14).fill(paper))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(ink))
    .background(RoundedRectangle(cornerRadius: 14).fill(line).offset(x: 6, y: 6))
  }

  private func send() {
    guard !store.replying else { return }
    store.send(store.draft)
    if store.replying { store.draft = "" }
  }

  @ViewBuilder private var memory: some View {
    if let model = store.current {
      let resident = model.residency != "Unloaded" && model.residency != "Failed"
      VStack(spacing: 8) {
        Bar(used: store.usedMemory / store.totalMemory, added: resident ? 0 : model.bytes / store.totalMemory, height: 18)
        HStack {
          Text("\(gb(store.usedMemory).replacingOccurrences(of: " GB", with: "")) GB used · \(gb(model.bytes)) model")
          Spacer()
          Text("\(Int((store.totalMemory / 1073741824).rounded())) GB memory · \(store.processor)")
        }.font(mono(11)).foregroundStyle(quiet)
        if model.fits { Text("Fig. 1 — \(model.name) fits in memory.").font(serif(16, italic: true)).foregroundStyle(quiet).padding(.top, 6) }
      }.frame(maxWidth: 760)
    }
  }
}

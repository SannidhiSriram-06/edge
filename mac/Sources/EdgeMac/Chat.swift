import AppKit
import EdgeKit
import SwiftUI

private struct Bottom: PreferenceKey {
  static let defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct ChatScreen: View {
  @ObservedObject var store: Store
  @ObservedObject var chat: ChatStore

  var body: some View {
    if chat.sessionID == nil {
      VStack(spacing: 0) {
        Spacer(minLength: 20)
        Eyebrow(text: "Local models, on your machine")
        VStack(spacing: 0) {
          Text("What would you like to work on")
          Text("in \(Text(folderName(chat.folder)).font(serif(52, italic: true)).foregroundStyle(signal).underline())?")
        }.font(serif(52)).padding(.top, 18)
        Composer(chat: chat).padding(.top, 44)
        memory.padding(.top, 56)
        Spacer(minLength: 20)
        Spacer(minLength: 20)
      }.padding(.horizontal, 32)
    } else {
      VStack(spacing: 0) {
        HStack {
          Text((chat.workingFolder as NSString).abbreviatingWithTildeInPath).font(mono(11)).foregroundStyle(quiet).lineLimit(1).truncationMode(.middle)
          Spacer()
        }.padding(.horizontal, 24).padding(.vertical, 10)
        line.frame(height: 1)
        transcript
        Composer(chat: chat).padding(.horizontal, 32).padding(.bottom, 20)
      }.padding(.top, 20)
    }
  }

  private var transcript: some View {
    GeometryReader { outer in
      ScrollViewReader { scroll in
        ScrollView {
          VStack(spacing: 0) {
            if let view = chat.view {
              Transcript(chat: chat, view: view) { id in chat.models.first { $0.id == id }?.name ?? id }
            }
            Color.clear.frame(height: 1).id("end").background(GeometryReader { end in
              Color.clear.preference(key: Bottom.self, value: end.frame(in: .named("transcript")).maxY)
            })
          }.frame(maxWidth: 760).frame(maxWidth: .infinity).padding(32)
        }
        .coordinateSpace(name: "transcript")
        .onPreferenceChange(Bottom.self) { bottom in
          if bottom - outer.size.height < 64 { chat.follow = true }
        }
        .onChange(of: chat.revision) { _, _ in
          if chat.follow { scroll.scrollTo("end", anchor: .bottom) }
        }
      }
    }
  }

  @ViewBuilder private var memory: some View {
    if let model = store.installed.first(where: { $0.id == chat.selected?.id }) ?? store.current {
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

func folderName(_ path: String) -> String {
  path == NSHomeDirectory() ? "Home" : (path as NSString).lastPathComponent
}

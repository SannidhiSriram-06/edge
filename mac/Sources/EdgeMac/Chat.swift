import AppKit
import EdgeKit
import SwiftUI

/// Watches the scroll view it is placed in: the wheel, the scroller and the keyboard all move its
/// clip view.
private struct ScrollWatcher: NSViewRepresentable {
  let chat: ChatStore

  final class Watcher: NSView {
    weak var chat: ChatStore?
    private var observer: NSObjectProtocol?
    private var last = 0.0

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let observer { NotificationCenter.default.removeObserver(observer) }
      observer = nil
      guard window != nil, let clip = enclosingScrollView?.contentView else { return }
      clip.postsBoundsChangedNotifications = true
      observer = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self, let chat = self.chat, let document = clip.documentView else { return }
          chat.follow = follows(was: chat.follow, from: self.last, to: clip.bounds.minY, visible: clip.bounds.height, content: document.frame.height)
          self.last = clip.bounds.minY
        }
      }
    }
  }

  func makeNSView(context: Context) -> Watcher {
    let view = Watcher()
    view.chat = chat
    return view
  }
  func updateNSView(_ view: Watcher, context: Context) { view.chat = chat }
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
          HStack(spacing: 0) { Text("in "); FolderMenu(chat: chat); Text("?") }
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
    ScrollViewReader { scroll in
      ScrollView {
        VStack(spacing: 0) {
          if let view = chat.view {
            Transcript(chat: chat, view: view) { id in chat.models.first { $0.id == id }?.name ?? id }
          }
          Color.clear.frame(height: 1).id("end")
        }.frame(maxWidth: 760).frame(maxWidth: .infinity).padding(32).background(ScrollWatcher(chat: chat))
      }
      // Coming back from another screen builds the view again, which would start at the top.
      .onAppear {
        chat.follow = true
        DispatchQueue.main.async { scroll.scrollTo("end", anchor: .bottom) }
      }
      .onChange(of: chat.revision) { _, _ in
        if chat.follow { scroll.scrollTo("end", anchor: .bottom) }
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

import AppKit
import EdgeKit
import SwiftUI

/// The saved conversations, under their folders.
struct Recents: View {
  @ObservedObject var store: Store
  @ObservedObject var chat: ChatStore

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 2) {
        if !chat.recents.isEmpty { Eyebrow(text: "Recent").padding(.bottom, 6) }
        ForEach(grouped(chat.recents, home: NSHomeDirectory())) { group in
          Text(group.label).font(mono(11)).foregroundStyle(quiet).padding(.top, 8).help(group.folder)
          ForEach(group.sessions) { row($0) }
        }
        if chat.moreRecents {
          Button("Show more") { chat.showMore() }.buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).padding(.top, 8)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
    .confirmationDialog("Delete this chat?", isPresented: Binding(get: { chat.removing != nil }, set: { if !$0 { chat.removing = nil } }), presenting: chat.removing) { session in
      Button("Delete", role: .destructive) { chat.remove(session) }
      Button("Cancel", role: .cancel) {}
    } message: { session in Text("“\(session.title)” will be permanently deleted.") }
  }

  @ViewBuilder private func row(_ session: Recent) -> some View {
    let current = chat.sessionID == session.id && store.screen == .chat
    if chat.renaming?.id == session.id {
      TextField("Chat name", text: $chat.newTitle).textFieldStyle(.plain).font(.system(size: 13)).padding(6)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(ink))
        .onSubmit { chat.rename() }.onExitCommand { chat.renaming = nil }
    } else {
      Button { chat.open(session.id); store.screen = .chat } label: {
        HStack(spacing: 6) {
          Text(session.title).font(.system(size: 13, weight: current ? .bold : .regular)).foregroundStyle(current ? signal : ink).lineLimit(1)
          Spacer(minLength: 0)
          if session.running { ProgressView().controlSize(.mini).accessibilityLabel("In progress") }
        }.padding(.vertical, 4).contentShape(Rectangle())
      }.buttonStyle(.plain).help(session.title)
        .contextMenu {
          Button("Rename") { chat.renaming = session; chat.newTitle = session.title }
          Button("Delete", role: .destructive) { chat.removing = session }
        }
    }
  }
}

/// The folder in the welcome question: recent ones, or any other.
struct FolderMenu: View {
  @ObservedObject var chat: ChatStore

  var body: some View {
    Menu {
      ForEach(folders, id: \.self) { folder in
        Button((folder as NSString).abbreviatingWithTildeInPath) { chat.folder = folder }
      }
      Divider()
      Button("Choose folder…") {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: chat.folder)
        panel.prompt = "Use folder"
        if panel.runModal() == .OK, let url = panel.url { chat.folder = url.path }
      }
    } label: {
      Text(folderName(chat.folder)).font(serif(52, italic: true)).foregroundStyle(signal).underline()
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    .accessibilityLabel("Working folder: \(folderName(chat.folder))")
  }

  private var folders: [String] {
    var seen = Set<String>()
    return ([chat.folder] + grouped(chat.recents, home: NSHomeDirectory()).map(\.folder) + [NSHomeDirectory()])
      .filter { seen.insert($0).inserted }
  }
}

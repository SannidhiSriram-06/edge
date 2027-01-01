import AppKit
import CoreText
import SwiftUI

struct Root: View {
  @ObservedObject var store: Store
  @ObservedObject var chat: ChatStore
  @AppStorage("appearance") private var appearance = "system"
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    HStack(spacing: 0) {
      sidebar.frame(width: 232)
      ink.frame(width: 1)
      VStack(spacing: 0) {
        ZStack(alignment: .top) {
          Backdrop(home: store.screen == .chat && chat.sessionID == nil)
          switch store.screen {
          case .chat: ChatScreen(store: store, chat: chat)
          case .models: ModelsScreen(store: store)
          case .connections: ConnectionsScreen(store: store)
          case .settings: SettingsScreen(store: store, chat: chat)
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).clipped()
        line.frame(height: 1)
        HStack { Text(store.status).font(mono(11)).foregroundStyle(quiet).lineLimit(1); Spacer() }.padding(.horizontal, 20).frame(height: 28)
      }
    }
    .foregroundStyle(ink).background(paper).ignoresSafeArea()
    .alert("Edge", isPresented: Binding(get: { store.error ?? chat.error != nil }, set: { if !$0 { store.error = nil; chat.error = nil } })) {
      Button("OK") {}
    } message: { Text(store.error ?? chat.error ?? "") }
    .task { await store.run() }
    .onAppear { apply(appearance) }
    .onChange(of: appearance) { _, value in apply(value) }
  }

  private func apply(_ value: String) {
    NSApp.appearance = value == "system" ? nil : NSAppearance(named: value == "dark" ? .darkAqua : .aqua)
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) { Logo(); Text("Edge").font(serif(30)) }.padding(.bottom, 24)
      line.frame(height: 1)
      Button { chat.new(); store.screen = .chat } label: {
        Text("+ New chat").font(.system(size: 14, weight: .semibold)).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
          .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink)).contentShape(Rectangle())
      }.buttonStyle(.plain).keyboardShortcut("n").padding(.top, 20)
      VStack(spacing: 0) { nav("01", "Chat", .chat); nav("02", "Models", .models); nav("03", "Connections", .connections) }.padding(.top, 24)
      Recents(store: store, chat: chat).padding(.top, 24)
      Spacer(minLength: 12)
      HStack {
        Button(scheme == .dark ? "Light mode" : "Dark mode") { appearance = scheme == .dark ? "light" : "dark" }
        Spacer()
        Button("Settings") { store.screen = .settings }.foregroundStyle(store.screen == .settings ? signal : ink)
      }.buttonStyle(.plain).font(.system(size: 13))
    }.padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 20)
  }

  private func nav(_ number: String, _ title: String, _ screen: Screen) -> some View {
    let active = store.screen == screen
    return Button { store.screen = screen } label: {
      VStack(spacing: 0) {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
          Text(number).font(mono(11)); Text(title).font(serif(21, italic: active)); Spacer()
        }.foregroundStyle(active ? signal : ink).padding(.vertical, 12)
        line.frame(height: 1)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
}

final class Delegate: NSObject, NSApplicationDelegate {
  let store: Store
  var window: NSWindow!
  private var scrolling: Any?
  init(store: Store) { self.store = store }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Open filling the screen between the menu bar and the Dock.
    let frame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
    window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.title = "Edge"
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: 1000, height: 700)
    window.contentView = NSHostingView(rootView: Root(store: store, chat: store.chat))
    window.setFrame(frame, display: true)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
    // Scrolling up is the person reading: the transcript stops following until they return to its end.
    scrolling = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [store] event in
      if event.scrollingDeltaY > 0 { MainActor.assumeIsolated { store.chat.follow = false } }
      return event
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    window.makeKeyAndOrderFront(nil); return false
  }
  func applicationWillTerminate(_ notification: Notification) {
    let done = DispatchSemaphore(value: 0)
    Task.detached { [service = store.service] in await service.stop(); done.signal() }
    _ = done.wait(timeout: .now() + 2)
  }
}

/// Without a main menu there is no ⌘Q, ⌘C or ⌘V.
@MainActor func mainMenu() -> NSMenu {
  let bar = NSMenu()
  func submenu(_ title: String, _ items: [(String, Selector, String)]) {
    let item = NSMenuItem(), menu = NSMenu(title: title)
    for (name, action, key) in items { menu.addItem(withTitle: name, action: action, keyEquivalent: key) }
    item.submenu = menu
    bar.addItem(item)
  }
  submenu("Edge", [("Hide Edge", #selector(NSApplication.hide(_:)), "h"), ("Quit Edge", #selector(NSApplication.terminate(_:)), "q")])
  submenu("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
    ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
  submenu("Window", [("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), ("Close", #selector(NSWindow.performClose(_:)), "w")])
  return bar
}

@main
struct EdgeApp {
  @MainActor static func main() {
    for url in Bundle.main.urls(forResourcesWithExtension: "woff2", subdirectory: nil) ?? [] {
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
    let app = NSApplication.shared
    let delegate = Delegate(store: Store())
    app.delegate = delegate
    app.mainMenu = mainMenu()
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
  }
}

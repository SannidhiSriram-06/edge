import SwiftUI

struct ConnectionsScreen: View {
  @ObservedObject var store: Store

  var body: some View {
    let shown = store.harnesses.filter { store.agentSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(store.agentSearch) }
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .bottom) {
          VStack(alignment: .leading) {
            Text("Connections").font(serif(48))
            Text("Apps and agents that can use your local models").font(serif(17, italic: true)).foregroundStyle(quiet)
          }
          Spacer()
          TextField("Search agents", text: $store.agentSearch).textFieldStyle(.plain).padding(.horizontal, 14).frame(width: 240, height: 44)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink))
        }.padding(.bottom, 10)
        ink.frame(height: 1)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 48), GridItem(.flexible())], spacing: 0) {
          ForEach(Array(shown.enumerated()), id: \.element.id) { index, harness in
            VStack(spacing: 0) {
              HStack(spacing: 18) {
                Text(String(format: "%02d", index + 1)).font(mono(11)).foregroundStyle(quiet)
                VStack(alignment: .leading, spacing: 2) {
                  Text(harness.name).font(serif(24))
                  Text(harness.connected ? "● Connected" : harness.installed ? "● Installed" : "○ Not installed")
                    .font(mono(11)).foregroundStyle(harness.installed ? signal : quiet)
                }
                Spacer()
                if harness.connected {
                  Button("Disconnect") { store.act("DisconnectHarness", ["harness": harness.id]) }.buttonStyle(Outlined())
                } else if harness.installed {
                  Button("Connect") { store.act("ConnectHarness", ["harness": harness.id, "installSkill": true]) }.buttonStyle(Outlined(filled: true))
                }
              }.frame(height: 76)
              line.frame(height: 1)
            }
          }
        }
        HStack(spacing: 12) {
          VStack(alignment: .leading) {
            Text("Manual setup").font(serif(26))
            Text(store.copied.map { "Copied \($0)" } ?? "Point any other app at Edge.").font(.system(size: 13)).foregroundStyle(quiet)
          }
          Spacer()
          copy("OpenAI compatible", "inference/v1")
          copy("Anthropic compatible", "inference")
        }.padding(24).overlay(RoundedRectangle(cornerRadius: 14).stroke(ink)).padding(.top, 56)
      }.padding(.horizontal, 40).padding(.vertical, 32)
    }.task { await store.loadHarnesses() }
  }

  private func copy(_ title: String, _ path: String) -> some View {
    Button(title) {
      let url = Service.base.appendingPathComponent(path).absoluteString
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(url, forType: .string)
      store.copied = url
    }.buttonStyle(Outlined())
  }
}

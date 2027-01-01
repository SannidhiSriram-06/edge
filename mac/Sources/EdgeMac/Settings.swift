import SwiftUI

struct SettingsScreen: View {
  @ObservedObject var store: Store
  @AppStorage("appearance") private var appearance = "system"
  @AppStorage("thinking") private var thinking = false
  @AppStorage("temperature") private var temperature = 1.0
  @AppStorage("maxTokens") private var maxTokens = 32768

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      VStack(alignment: .leading, spacing: 0) {
        Text("Settings").font(serif(36)).padding(.bottom, 16)
        ForEach(["Appearance", "Chat", "Storage", "Network"], id: \.self) { name in
          Button { store.settingsSection = name } label: {
            Text(name).font(serif(19, italic: store.settingsSection == name)).foregroundStyle(store.settingsSection == name ? signal : ink)
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
          }.buttonStyle(.plain)
          line.frame(height: 1)
        }
        Spacer()
      }.padding(.horizontal, 24).padding(.vertical, 32).frame(width: 200)
      line.frame(width: 1)
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Eyebrow(text: store.settingsSection).padding(.bottom, 10)
          ink.frame(height: 1)
          switch store.settingsSection {
          case "Appearance":
            row("Theme", "How Edge looks.") {
              Picker("Theme", selection: $appearance) { Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark") }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
          case "Chat": chat
          case "Storage":
            row("Models folder", "Downloaded models are kept here.") {
              Button("Show in Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".edge/models")) }.buttonStyle(Outlined())
            }
          default:
            row("Local address", "Only this Mac can reach it.") { Text(Service.base.absoluteString).font(mono(13)).textSelection(.enabled) }
          }
        }.padding(.horizontal, 48).padding(.vertical, 44)
      }
    }
  }

  private func row(_ title: String, _ hint: String, @ViewBuilder _ control: () -> some View) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 24) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.system(size: 15, weight: .semibold))
          Text(hint).font(.system(size: 13)).foregroundStyle(quiet)
        }
        Spacer()
        control()
      }.padding(.vertical, 16)
      line.frame(height: 1)
    }
  }

  @ViewBuilder private var chat: some View {
    row("Default permissions", "Applies to new agent sessions, such as from the edge command.") {
      Button(store.permissions == "full" ? "Full access" : "Read only") {
        store.permissions = store.permissions == "full" ? "read_only" : "full"
        store.act("SetDefaultChatMode", ["mode": store.permissions])
      }.buttonStyle(Outlined())
    }
    row("Tool calls per turn", "Pauses an agent turn after this many tool calls.") {
      Stepper("\(store.toolCalls)", value: Binding(get: { store.toolCalls }, set: {
        store.toolCalls = $0
        store.act("SetMaxToolCallsPerTurn", ["maxToolCallsPerTurn": $0])
      }), in: 10...1000, step: 10).font(mono(13))
    }
    VStack(alignment: .leading, spacing: 10) {
      HStack { Text("Custom instructions").font(.system(size: 15, weight: .semibold)); Spacer()
        Button("Save") { store.act("SetChatInstructions", store.instructions.isEmpty ? [:] : ["instructions": store.instructions]) }.buttonStyle(Outlined()) }
      TextEditor(text: $store.instructions).font(serif(17, italic: true)).scrollContentBackground(.hidden).frame(height: 96).padding(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ink))
    }.padding(.vertical, 16)
    Eyebrow(text: "Model defaults").padding(.top, 22).padding(.bottom, 10)
    ink.frame(height: 1)
    row("Thinking", "How long the model reasons before answering.") {
      HStack(spacing: 0) {
        ForEach([false, true], id: \.self) { on in
          Button { thinking = on } label: {
            Text(on ? "High" : "Off").font(.system(size: 13, weight: thinking == on ? .bold : .regular))
              .frame(width: 72, height: 44).foregroundStyle(thinking == on ? onSignal : ink).background(thinking == on ? signal : paper)
          }.buttonStyle(.plain)
        }
      }.clipShape(RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(ink))
    }
    row("Temperature", "Higher is more varied.") {
      HStack(spacing: 14) {
        Slider(value: $temperature, in: 0...2, step: 0.1).frame(width: 300).tint(signal)
        Text(String(format: "%.1f", temperature)).font(mono(13))
      }
    }
    row("Max output tokens", "The longest a single reply can be.") {
      TextField("32768", value: $maxTokens, format: .number.grouping(.never)).textFieldStyle(.plain).font(mono(13))
        .padding(.horizontal, 14).frame(width: 120, height: 44).overlay(RoundedRectangle(cornerRadius: 8).stroke(ink))
    }
  }
}

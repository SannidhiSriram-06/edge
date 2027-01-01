import SwiftUI

struct SettingsScreen: View {
  @ObservedObject var store: Store
  @ObservedObject var chat: ChatStore
  @AppStorage("appearance") private var appearance = "system"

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
          case "Chat": chatRows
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

  @ViewBuilder private var chatRows: some View {
    row("Default permissions", "Applies to new chats, and to new agent sessions from the edge command.") {
      if let mode = chat.defaultMode {
        Button(mode == .full ? "Full access" : "Read only") { chat.setDefaultMode(mode == .full ? .readOnly : .full) }.buttonStyle(Outlined())
      }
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
    if let model = chat.selected {
      Eyebrow(text: "Defaults for \(model.name)").padding(.top, 22).padding(.bottom, 10)
      ink.frame(height: 1)
      Group {
        if let current = chat.savedReasoning {
          row("Thinking", "How long the model reasons before answering.") {
            HStack(spacing: 0) {
              ForEach(model.efforts.filter { !model.mandatory || ($0 != "none" && $0 != "off") }, id: \.self) { level in
                Button { chat.saveReasoning(level) } label: {
                  Text(level == "none" || level == "off" ? "Off" : level.capitalized).font(.system(size: 13, weight: current == level ? .bold : .regular))
                    .frame(minWidth: 72, minHeight: 44).foregroundStyle(current == level ? onSignal : ink).background(current == level ? signal : paper)
                }.buttonStyle(.plain)
              }
            }.clipShape(RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(ink))
          }
        }
        row("Temperature", "Higher is more varied. Also applies to the local API and connected agents.") {
          HStack(spacing: 14) {
            Slider(value: $chat.temperatureShown, in: 0...2) { moving in
              if !moving { chat.setTemperature(chat.temperatureShown) }
            }.frame(width: 240).tint(signal)
            Text(chat.temperature == nil ? "Model default" : String(format: "%.1f", chat.temperatureShown)).font(mono(13))
            if chat.temperature != nil { Button("Reset") { chat.setTemperature(nil) } }
          }
        }
        row("Max output tokens", "The longest a single reply can be. Empty uses the model's own.") {
          TextField("Model default", text: $chat.maxTokensShown, onEditingChanged: { editing in if !editing { chat.saveMaxTokens() } })
            .textFieldStyle(.plain).font(mono(13))
            .onSubmit { chat.saveMaxTokens() }
            .onDisappear { chat.saveMaxTokens() }
            .padding(.horizontal, 14).frame(width: 140, height: 44).overlay(RoundedRectangle(cornerRadius: 8).stroke(ink))
        }
      }.task(id: model.id) { await chat.loadSettings() }
    }
  }
}

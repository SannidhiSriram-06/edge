import SwiftUI

struct ModelsScreen: View {
  @ObservedObject var store: Store

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .bottom, spacing: 28) {
          Text("Models").font(serif(48)).padding(.bottom, 6)
          Spacer()
          tab("Your models (\(store.installed.count))", !store.explore) { store.explore = false }
          tab("Explore", store.explore) { store.explore = true }
        }
        ink.frame(height: 1)
        if store.explore { exploreView } else { yourModels }
      }.padding(.horizontal, 40).padding(.vertical, 24).padding(.top, 8)
    }
    .confirmationDialog("Remove \(store.removing?.name ?? "")?", isPresented: Binding(get: { store.removing != nil }, set: { if !$0 { store.removing = nil } })) {
      Button("Remove", role: .destructive) { if let model = store.removing { store.act("RemoveLocalModel", ["modelId": model.id]) } }
    } message: { Text("Its files are deleted from this Mac.") }
  }

  private func tab(_ title: String, _ active: Bool, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(active ? ink : quiet)
        .frame(height: 42).overlay(alignment: .bottom) { (active ? signal : .clear).frame(height: 2) }
    }.buttonStyle(.plain)
  }

  private var freeDisk: Double {
    let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
    return Double(values?.volumeAvailableCapacityForImportantUsage ?? 0)
  }

  private func stat(_ value: String, _ label: String, _ color: Color = ink) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(value).font(serif(52)).foregroundStyle(color)
      Text(label.uppercased()).font(mono(11)).foregroundStyle(quiet)
    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 18)
  }

  @ViewBuilder private var yourModels: some View {
    HStack(spacing: 24) {
      stat("\(Int((store.totalMemory / 1073741824).rounded())) GB", "Memory · \(store.processor)", signal)
      line.frame(width: 1)
      stat(gb(freeDisk), "Free disk")
      line.frame(width: 1)
      stat("\(store.installed.count)", "Downloaded models")
    }.fixedSize(horizontal: false, vertical: true)
    line.frame(height: 1)
    Eyebrow(text: "On this Mac").padding(.top, 28).padding(.bottom, 12)
    ink.frame(height: 1)
    ForEach(Array(store.installed.enumerated()), id: \.element.id) { index, model in
      HStack(spacing: 16) {
        Text(String(format: "%02d", index + 1)).font(mono(11)).foregroundStyle(quiet).frame(width: 40, alignment: .leading)
        VStack(alignment: .leading, spacing: 4) {
          Text(model.name).font(serif(24))
          Text("\(model.variant) · \(Int(model.context / 1024))K context").font(mono(11)).foregroundStyle(quiet)
        }.frame(width: 300, alignment: .leading)
        VStack(spacing: 6) {
          Bar(used: model.bytes / store.totalMemory)
          HStack {
            Text("\(gb(model.bytes)) of \(Int((store.totalMemory / 1073741824).rounded())) GB")
            Spacer()
            if model.tokensPerSecond > 0 { Text("est. \(Int(model.tokensPerSecond.rounded())) tok/s") }
          }.font(mono(11))
        }
        loadButton(model).frame(width: 150)
        Menu("⋯") { Button("Remove…", role: .destructive) { store.removing = model } }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 44).accessibilityLabel("More options for \(model.name)")
      }.padding(.vertical, 22)
      line.frame(height: 1)
    }
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        Text("Explore more models").font(serif(24))
        Text("Each one is assessed for your machine.").font(.system(size: 13)).foregroundStyle(quiet)
      }
      Spacer()
      Button("Explore →") { store.explore = true }.buttonStyle(.plain).foregroundStyle(signal).font(.system(size: 14, weight: .semibold))
    }.padding(24).overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ink, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))).padding(.top, 36)
  }

  @ViewBuilder private func loadButton(_ model: Model) -> some View {
    switch model.residency {
    case "Ready": Button("Stop") { store.act("StopActiveLocalModel", [:]) }.buttonStyle(Outlined())
    case "Requested", "Loading": Text("Loading…").font(mono(12))
    case "Stopping": Text("Stopping…").font(mono(12))
    default: Button("Load") { store.chat.setModel(model.id); store.act("LoadLocalModel", ["modelId": model.id]) }.buttonStyle(Outlined(filled: store.current?.id == model.id))
    }
  }

  private var byId: [String: Model] { Dictionary(store.models.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }

  private func fitLabel(_ model: Model) -> String { !model.fits ? "Doesn't fit" : model.streams ? "Streams from SSD" : "Fits in memory" }

  @ViewBuilder private var exploreView: some View {
    let all = byId
    TextField("Search the catalog by name", text: $store.modelSearch).textFieldStyle(.plain).font(serif(18, italic: store.modelSearch.isEmpty)).frame(height: 44)
    line.frame(height: 1)
    if store.modelSearch.isEmpty {
      let picks = Array(store.picks.prefix(3))
      let picked = picks.first { $0.id == store.openPick } ?? picks.first
      Eyebrow(text: "Edge picks").padding(.top, 16).padding(.bottom, 8)
      line.frame(height: 1)
      HStack(alignment: .top, spacing: 0) {
        ForEach(Array(picks.enumerated()), id: \.element.id) { index, pick in
          if let model = all[pick.chosen] {
            Button { store.openPick = pick.id } label: {
              VStack(alignment: .leading, spacing: 8) {
                HStack { Text(pick.name).font(serif(22)).lineLimit(1); Spacer(); Text(String(format: "%02d", index + 1)).font(mono(11)).foregroundStyle(quiet) }
                Text("\(model.variant) · est. \(Int(model.tokensPerSecond.rounded())) tok/s").font(mono(11)).foregroundStyle(quiet)
                Bar(used: model.memoryBytes / store.totalMemory)
                HStack { Text(fitLabel(model)); Spacer(); Text(gb(model.bytes)).font(mono(12)) }.font(.system(size: 12))
              }.padding(.horizontal, 18).padding(.vertical, 14).background(picked?.id == pick.id ? wash : paper)
                .overlay(alignment: .top) { (picked?.id == pick.id ? signal : .clear).frame(height: 3) }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            line.frame(width: 1)
          }
        }
      }.fixedSize(horizontal: false, vertical: true)
      line.frame(height: 1)
      if let pick = picked { detail(pick.name, pick.rungs.compactMap { all[$0] }, best: pick.chosen) }
    } else {
      let found = store.models.filter { $0.name.localizedCaseInsensitiveContains(store.modelSearch) }
      if found.isEmpty { Text("Nothing in the catalog matches.").font(serif(18, italic: true)).foregroundStyle(quiet).padding(.top, 20) }
      ForEach(found.prefix(30)) { model in
        HStack {
          Text(model.name).font(serif(20)); Text(model.variant).font(mono(11)).foregroundStyle(quiet)
          Spacer()
          Text(fitLabel(model)).font(.system(size: 12)).foregroundStyle(quiet)
          Text(gb(model.bytes)).font(mono(12)).frame(width: 90, alignment: .trailing)
          download(model)
        }.padding(.vertical, 10)
        line.frame(height: 1)
      }
    }
  }

  @ViewBuilder private func download(_ model: Model) -> some View {
    if model.installed { Text("Downloaded").font(mono(12)).frame(minWidth: 130) }
    else if let progress = model.downloading {
      Button("Cancel \(Int(progress * 100))%") { store.act("CancelLocalModelSync", ["modelId": model.id]) }.buttonStyle(Outlined()).frame(minWidth: 130)
    } else {
      Button("Download \(gb(model.bytes))") { store.act("SyncLocalModel", ["modelId": model.id]) }.buttonStyle(Outlined(filled: model.fits)).disabled(!model.fits).frame(minWidth: 130)
    }
  }

  private func detail(_ name: String, _ rungs: [Model], best: String) -> some View {
    let shown = Array(rungs.prefix(3))
    let main = shown.first { $0.id == best } ?? shown.first
    return VStack(alignment: .leading, spacing: 12) {
      Text(name).font(serif(28))
      HStack(alignment: .top, spacing: 12) {
        ForEach(shown) { model in
          VStack(alignment: .leading, spacing: 6) {
            HStack { Text(model.variant).font(serif(20)); Spacer(); if model.id == best { Text("best fit").italic().font(.system(size: 12)).foregroundStyle(signal) } }
            Text("\(Int(model.context / 1024))K context").font(mono(11)).foregroundStyle(quiet)
            HStack { Text("Est. \(Int(model.tokensPerSecond.rounded())) tok/s").bold(); Spacer(); Text(gb(model.bytes)).font(mono(13)) }.font(.system(size: 13))
          }.padding(.horizontal, 16).padding(.vertical, 12).overlay(RoundedRectangle(cornerRadius: 10).stroke(model.id == best ? signal : line))
        }
      }
      if let model = main {
        Bar(used: model.memoryBytes / store.totalMemory, height: 22)
        HStack {
          Text("Fig. 2 — how \(model.variant) runs on your machine").font(serif(14, italic: true)).foregroundStyle(quiet)
          Spacer()
          Text("\(gb(model.memoryBytes)) in memory · \(gb(model.diskBytes)) from SSD").font(.system(size: 13))
        }
        HStack { Spacer(); download(model) }
      }
    }.padding(.horizontal, 22).padding(.vertical, 18).overlay(RoundedRectangle(cornerRadius: 14).stroke(ink)).padding(.top, 18)
  }
}

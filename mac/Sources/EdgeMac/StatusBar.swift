import EdgeKit
import SwiftUI

/// The strip under every screen: the model's state, then memory and context drawn to scale.
struct StatusBar: View {
  @ObservedObject var store: Store
  @ObservedObject var chat: ChatStore

  var body: some View {
    HStack(spacing: 24) {
      Text(store.status).font(mono(11)).foregroundStyle(quiet).lineLimit(1)
      memory
      context
      Spacer(minLength: 0)
    }.padding(.horizontal, 20).frame(height: 28)
  }

  private var model: Model? { store.installed.first { $0.id == chat.selected?.id } ?? store.current }

  /// What is in use now, and in a lighter shade what the chosen model would add once loaded.
  private var memory: some View {
    let resident = model.map { $0.residency != "Unloaded" && $0.residency != "Failed" } ?? true
    let added = resident ? 0 : model?.bytes ?? 0
    return meter("Memory", Bar(used: store.usedMemory / store.totalMemory, added: added / store.totalMemory, height: 8),
      memoryLabel(used: store.usedMemory, total: store.totalMemory))
      .help(added > 0 ? "\(model?.name ?? "The model") adds \(gb(added)) when loaded" : "Memory in use on this Mac")
  }

  /// The open chat's context, or an empty one of the chosen model's size before a chat starts.
  @ViewBuilder private var context: some View {
    let reported = chat.view?.context
    let limit = reported?.limit ?? model.map { Int($0.context) }
    if reported != nil || (limit ?? 0) > 0 {
      let figures = ContextMeter(used: reported?.used ?? 0, limit: limit)
      Button { store.contextOpen.toggle() } label: {
        meter("Context", Bar(used: figures.fraction, height: 8), figures.label).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel("Context \(figures.label)")
        .popover(isPresented: $store.contextOpen, arrowEdge: .top) { detail(figures) }
    }
  }

  private func meter(_ title: String, _ bar: Bar, _ figures: String) -> some View {
    HStack(spacing: 8) {
      Text(title)
      bar.frame(width: 120)
      Text(figures)
    }.font(mono(11)).foregroundStyle(quiet).lineLimit(1).fixedSize()
  }

  private func detail(_ figures: ContextMeter) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Context").font(serif(20))
      Bar(used: figures.fraction, height: 8)
      row("Used", tokens(figures.used))
      if let free = figures.free, let limit = figures.limit, let percent = figures.percent {
        row("Free", free)
        row("Limit", tokens(limit))
        row("Full", percent)
      }
      Text(chat.view?.live.compacting == true ? "Summarizing earlier messages to make room…" : "Earlier messages are summarized when the context fills up.")
        .font(.system(size: 11)).foregroundStyle(quiet).fixedSize(horizontal: false, vertical: true)
    }.padding(16).frame(width: 240).foregroundStyle(ink).presentationBackground(paper)
  }

  private func row(_ name: String, _ value: String) -> some View {
    HStack { Text(name).foregroundStyle(quiet); Spacer(); Text(value) }.font(mono(11))
  }
}

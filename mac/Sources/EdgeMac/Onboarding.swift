import SwiftUI

struct Recommendations: Decodable {
    struct Model: Decodable, Identifiable {
        let name: String
        let chosen: String?
        var id: String { name }
    }
    let models: [Model]
}

@MainActor final class OnboardingStore: ObservableObject {
    @Published var pending = false
    @Published var recommended: [Recommendations.Model] = []
    @Published var error: String?

    func load() async {
        struct State: Decodable { let onboarding: String }
        var state: State?
        while state == nil && !Task.isCancelled {
            state = try? await Service.shared.query("GetOnboarding", as: State.self)
            if state == nil { try? await Task.sleep(for: .seconds(2)) }
        }
        do {
            pending = state?.onboarding == "Pending"
            guard pending else { return }
            let list: Recommendations = try await Service.shared.query("GetRecommendations", timeout: 180)
            recommended = Array(list.models.filter { $0.chosen != nil }.prefix(3))
        } catch { self.error = error.localizedDescription }
    }

    func finish(downloading model: String? = nil) {
        Task {
            do {
                if let model { try await Service.shared.call("SyncLocalModel", ["modelId": model]) }
                try await Service.shared.call("CompleteOnboarding")
                pending = false
            } catch { self.error = error.localizedDescription }
        }
    }
}

/// First run: a welcome and the models recommended for this Mac.
struct OnboardingView: View {
    @ObservedObject var store: OnboardingStore
    let downloading: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Logo(size: 64)
            Text("Welcome to \(Text("Edge.").font(.serif(48, italic: true)).foregroundColor(Palette.clay))").font(.serif(48))
            Text("Models run on this Mac. Pick one to start with; you can add more later.").font(.sans(16)).foregroundStyle(Palette.soft)
            VStack(spacing: 10) {
                if store.recommended.isEmpty && store.error == nil { ProgressView("Finding models that suit your Mac…") }
                ForEach(store.recommended) { model in
                    HStack {
                        Text(model.name).font(.serif(26))
                        Spacer()
                        Button("Download") { store.finish(downloading: model.chosen); downloading() }.buttonStyle(EdgeButton(kind: .primary))
                    }.padding(18).card(22)
                }
            }.frame(width: 520)
            if let error = store.error { Text(error).font(.sans(13)).foregroundStyle(Palette.clayText) }
            Button("Skip for now") { store.finish() }.buttonStyle(EdgeButton(kind: .ghost))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.page)
    }
}

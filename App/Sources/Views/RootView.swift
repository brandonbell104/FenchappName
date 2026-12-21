import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = 0

    var body: some View {
        @Bindable var model = model
        if model.settings.onboarded {
            TabView(selection: $tab) {
                PathView().tabItem { Label("Learn", systemImage: "map.fill") }.tag(0)
                PracticeView().tabItem { Label("Practice", systemImage: "arrow.triangle.2.circlepath") }
                    .badge(model.progress.dueIDs(now: Date()).count).tag(1)
                WordsView().tabItem { Label("Words", systemImage: "character.book.closed.fill") }.tag(2)
                StatsView().tabItem { Label("Progress", systemImage: "chart.bar.fill") }.tag(3)
            }
            .alert("Your progress couldn’t be saved", isPresented: $model.saveFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your iPhone may be out of storage. Free up some space, then finish another lesson.")
            }
        } else {
            OnboardingView()
        }
    }
}

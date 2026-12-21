import FrenchCore
import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var page = 0
    @State private var goal = 20

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            ScrollView {
                switch page {
                case 0: welcome
                case 1: method
                default: goals
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            Button(page == 2 ? "Start learning" : "Continue") {
                if page < 2 {
                    withAnimation { page += 1 }
                } else {
                    var s = model.settings
                    s.dailyGoal = goal
                    s.onboarded = true
                    model.settings = s
                }
            }
            .buttonStyle(MainButton())
            .accessibilityIdentifier("onboarding-next")
        }
        .padding(24)
        .readable()
        .background(Theme.page.ignoresSafeArea())
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            if let rooster = UIImage.named(picture: "1f413") {
                Image(uiImage: rooster).resizable().scaledToFit().frame(width: 170, height: 170).accessibilityHidden(true)
            }
            Text("Deux Mille").font(.system(.largeTitle, design: .rounded).bold())
            Text("Learn the 2,000 French words people really use, ranked by how often they’re spoken.")
                .font(.title3).multilineTextAlignment(.center)
            Text("The first 100 alone make up more than half of everyday conversation.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var method: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Five words at a time").font(.system(.largeTitle, design: .rounded).bold())
            row("ear.fill", "Hear it", "Every word and sentence is spoken aloud.")
            row("photo.fill", "Picture it", "Images and sound-alike hooks make words stick.")
            row("text.bubble.fill", "Use it", "Practice each word in real sentences.")
            row("mic.fill", "Say it", "Speak and see whether you were understood.")
            Text("No spelling tests and no grammar drills.").foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose a daily goal").font(.system(.largeTitle, design: .rounded).bold())
            Text("You can change this at any time.").foregroundStyle(.secondary)
            ForEach(DailyGoal.all, id: \.xp) { g in
                Button { goal = g.xp } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(g.name).font(.system(.headline, design: .rounded))
                            Text(g.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: goal == g.xp ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(Theme.blue)
                    }
                    .card()
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(goal == g.xp ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.title2).foregroundStyle(Theme.blue).frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.headline, design: .rounded))
                Text(text).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

enum DailyGoal {
    static let all: [(xp: Int, name: String, detail: String)] = [
        (10, "Easy", "1 lesson a day"), (20, "Steady", "2 lessons a day"), (40, "Serious", "3 to 4 lessons a day"),
    ]
}

extension UIImage {
    static func named(picture: String) -> UIImage? {
        Bundle.main.url(forResource: picture, withExtension: "webp", subdirectory: "Pictures").flatMap { UIImage(contentsOfFile: $0.path) }
    }
}

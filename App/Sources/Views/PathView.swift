import FrenchCore
import SwiftUI

/// The learning path: 100 units, each a short winding trail of lessons ending in a checkpoint.
struct PathView: View {
    @Environment(AppModel.self) private var model
    @State private var session: SessionKind?
    @State private var chosen: Step?
    @State private var jump: Int?
    /// Started once the sheet has closed, so the two presentations never overlap.
    @State private var pending: SessionKind?

    private var units: Int { Course.unitCount(words: model.list.words.count) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 28) {
                        ForEach(0..<units, id: \.self) { unit in
                            UnitView(unit: unit, open: { chosen = $0 }, jump: { jump = unit }).id(unit)
                        }
                        if model.progress.stepsDone >= units * Course.stepsPerUnit {
                            Text("You’ve finished all 2,000 words. Keep them fresh in Practice!")
                                .font(.headline).multilineTextAlignment(.center).padding()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .readable()
                }
                .onAppear { proxy.scrollTo(min(model.progress.nextStep.unit, units - 1), anchor: .top) }
            }
            .background(Theme.page.ignoresSafeArea())
            .safeAreaInset(edge: .top) { TodayBar() }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $chosen, onDismiss: { session = pending; pending = nil }) { step in
            StepSheet(step: step) { pending = .lesson(step); chosen = nil }
        }
        .confirmationDialog("Test out of earlier units?", isPresented: .init(get: { jump != nil }, set: { if !$0 { jump = nil } }),
                            titleVisibility: .visible, presenting: jump) { unit in
            Button("Take the test") { session = .jump(unit: unit) }
            Button("Not now", role: .cancel) {}
        } message: { unit in
            Text("Get 16 of 20 right on unit \(unit + 1) and everything up to it counts as learned.")
        }
        .fullScreenCover(item: $session) { SessionView(session: model.makeSession($0)) }
    }
}

struct TodayBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let today = model.progress.xp(on: Date())
        let goal = max(1, model.settings.dailyGoal)
        let streak = model.progress.streak(now: Date())
        HStack(spacing: 14) {
            Label("\(streak)", systemImage: "flame.fill").foregroundStyle(streak > 0 ? Theme.red : .secondary)
                .accessibilityLabel("\(streak) day streak")
            ProgressView(value: min(1, Double(today) / Double(goal))).tint(Theme.gold)
                .accessibilityLabel("Daily goal").accessibilityValue("\(today) of \(goal) points")
            Label("\(model.progress.learnedCount)", systemImage: "character.book.closed.fill").foregroundStyle(Theme.blue)
                .accessibilityLabel("\(model.progress.learnedCount) words learned")
        }
        .font(.system(.headline, design: .rounded))
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }
}

private struct UnitView: View {
    @Environment(AppModel.self) private var model
    let unit: Int
    let open: (Step) -> Void
    let jump: () -> Void

    var body: some View {
        let ids = Course.wordIDs(unit: unit)
        let next = model.progress.stepsDone
        let locked = unit * Course.stepsPerUnit > next
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Unit \(unit + 1)").font(.system(.title2, design: .rounded).bold())
                Text("Words \(ids.lowerBound)–\(ids.upperBound)").font(.subheadline.weight(.semibold))
                Text(ids.prefix(6).map { model.list[$0].fr }.joined(separator: " · ") + " …").font(.subheadline)
                if locked {
                    Button("Test out up to here", action: jump)
                        .font(.subheadline.weight(.semibold))
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
            }
            .foregroundStyle(locked ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(locked ? Theme.card : Theme.fill, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(locked ? Theme.line : .clear))

            ForEach(0..<Course.stepsPerUnit, id: \.self) { i in
                let step = Step(unit: unit, index: i)
                StepNode(step: step, state: step.number < next ? .done : step.number == next ? .current : .locked) { open(step) }
                    .offset(x: [0, 58, 84, 40, 0][i] * (unit.isMultiple(of: 2) ? 1 : -1))
            }
        }
    }
}

private struct StepNode: View {
    enum Progress { case done, current, locked }
    let step: Step
    let state: Progress
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if state == .current {
                    Circle().stroke(Theme.gold, lineWidth: 6).frame(width: 92, height: 92)
                }
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .bold))
                    .frame(width: 72, height: 72)
                    .foregroundStyle(state == .locked ? Color.secondary : .white)
                    .background(fill, in: Circle())
            }
            .frame(width: 96, height: 96)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(state == .locked)
        .accessibilityLabel(step.isCheckpoint ? "Checkpoint" : "Lesson \(step.index + 1)")
        .accessibilityValue(state == .done ? "Finished" : state == .current ? "Next up" : "Locked")
        .accessibilityIdentifier(state == .current ? "current-step" : "step-\(step.number)")
    }

    private var icon: String {
        if step.isCheckpoint { return state == .done ? "crown.fill" : "flag.checkered" }
        switch state {
        case .done: return "checkmark"
        case .current: return "play.fill"
        case .locked: return "lock.fill"
        }
    }

    private var fill: Color {
        switch state {
        case .done: return Theme.gold
        case .current: return Theme.fill
        case .locked: return Theme.line
        }
    }
}

/// What a step contains, before starting it.
private struct StepSheet: View {
    @Environment(AppModel.self) private var model
    let step: Step
    let start: () -> Void

    var body: some View {
        let done = step.number < model.progress.stepsDone
        VStack(alignment: .leading, spacing: 16) {
            Text(step.isCheckpoint ? "Unit \(step.unit + 1) checkpoint" : "Lesson \(step.index + 1)")
                .font(.system(.title, design: .rounded).bold())
            if step.isCheckpoint {
                Text("Twenty questions, one for each word in the unit. Get 16 right to open the next unit.")
            } else {
                Text(done ? "Go over these words again:" : "Five new words:").foregroundStyle(.secondary)
                Text(Course.wordIDs(step: step).map { model.list[$0].display }.joined(separator: ", "))
                    .font(.system(.title3, design: .rounded).weight(.semibold))
            }
            Spacer(minLength: 0)
            Button(step.isCheckpoint ? "Start checkpoint" : done ? "Practice again" : "Start lesson", action: start)
                .buttonStyle(MainButton())
                .accessibilityIdentifier("start")
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.height(300), .large])
        .presentationDragIndicator(.visible)
    }
}

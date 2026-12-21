import FrenchCore
import SwiftUI

struct SessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var session: SessionModel
    @State private var leaving = false
    @State private var saved = false

    var body: some View {
        Group {
            if session.phase == .finished {
                SummaryView(session: session) { dismiss() }
            } else if let exercise = session.current {
                VStack(spacing: 0) {
                    top
                    ExerciseView(exercise: exercise, session: session)
                        .id("\(exercise.id)-\(session.index)")      // a repeated question starts fresh
                        .transition(.opacity)
                }
                .readable()
            }
        }
        .background(Theme.page.ignoresSafeArea())
        .sensoryFeedback(trigger: session.phase) { _, phase in
            switch phase {
            case .answered(let correct): return correct ? .success : .error
            case .finished: return .success
            case .asking: return nil
            }
        }
        .onChange(of: session.phase, initial: true) { _, phase in
            guard phase == .finished, !saved else { return }
            saved = true
            model.speaker.stop()
            if session.asked > 0 { model.complete(session.kind, results: session.firstTry, xp: session.xp, passed: session.passed) }
        }
        .onDisappear {
            model.speaker.stop()
            model.listener.cancel()
        }
        .confirmationDialog("Leave this session?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { dismiss() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("Your answers so far won’t be saved.")
        }
        .interactiveDismissDisabled()
    }

    private var top: some View {
        HStack(spacing: 14) {
            Button { leaving = true } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .foregroundStyle(.secondary)
            .accessibilityLabel("Close")
            ProgressView(value: session.fraction).tint(Theme.gold).accessibilityLabel("Session progress")
        }
        .padding(.horizontal, 16)
    }
}

/// Asks one question and shows whether the answer was right.
struct ExerciseView: View {
    @Environment(AppModel.self) private var model
    let exercise: Exercise
    let session: SessionModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                question.padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .disabled(session.phase != .asking)
        }
        .safeAreaInset(edge: .bottom) {
            if case .answered(let correct) = session.phase {
                FeedbackPanel(exercise: exercise, correct: correct) { session.next() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: session.phase)
    }

    @ViewBuilder private var question: some View {
        let w = exercise.word
        switch exercise.kind {
        case .intro:
            IntroView(word: w) { session.next() }
        case .listen(let options):
            ChoiceView(title: "What does it mean?", word: w, options: options, style: .meaning, answer: session.answer)
        case .picture(let options):
            ChoiceView(title: "Which one did you hear?", word: w, options: options, style: .picture, answer: session.answer)
        case .recall(let options):
            ChoiceView(title: "Which is the French word?", word: w, options: options, style: .french, answer: session.answer)
        case .blank(let sentence, let options):
            BlankView(word: w, sentence: sentence, options: options, answer: session.answer)
        case .build(let sentence, let tiles):
            BuildView(sentence: sentence, tiles: tiles, answer: session.answer)
        case .match(let words):
            MatchView(words: words, answer: session.answer)
        case .speakWord:
            SpeakView(word: w, sentence: nil, answer: session.answer, skip: session.skipSpeaking)
        case .speakSentence(let sentence):
            SpeakView(word: w, sentence: sentence, answer: session.answer, skip: session.skipSpeaking)
        }
    }
}

private struct FeedbackPanel: View {
    @Environment(AppModel.self) private var model
    let exercise: Exercise
    let correct: Bool
    let next: () -> Void

    private var sentence: Sentence? {
        switch exercise.kind {
        case .blank(let s, _), .build(let s, _), .speakSentence(let s): return s
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(correct ? "That’s right" : "Not quite", systemImage: correct ? "checkmark.circle.fill" : "arrow.uturn.left.circle.fill")
                .font(.system(.title2, design: .rounded).bold())
                .foregroundStyle(correct ? Theme.green : Theme.red)
            if case .match = exercise.kind {} else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sentence?.fr ?? exercise.word.display).font(.system(.headline, design: .rounded))
                        Text(sentence?.en ?? exercise.word.en).foregroundStyle(.secondary)
                        if !correct, sentence == nil, !model.hook(for: exercise.word).isEmpty {
                            Label(model.hook(for: exercise.word), systemImage: "lightbulb.fill").font(.subheadline)
                        }
                    }
                    Spacer()
                    Button {
                        if let sentence { model.speaker.say(sentence, of: exercise.word) } else { model.speaker.say(exercise.word) }
                    } label: {
                        Image(systemName: "speaker.wave.2.fill").font(.title3).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Play")
                }
            }
            Button("Continue", action: next)
                .buttonStyle(MainButton(color: correct ? Color(red: 0.11, green: 0.48, blue: 0.3) : Theme.fill))
                .accessibilityIdentifier("continue")
        }
        .padding(20)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                .fill(Theme.card).ignoresSafeArea()
                .shadow(color: .black.opacity(0.12), radius: 12, y: -2)
        }
        .onAppear {
            guard model.settings.autoplay else { return }
            // After a sentence is put together, hear it whole.
            switch exercise.kind {
            case .blank(let s, _), .build(let s, _): model.speaker.say(s, of: exercise.word)
            case .recall: model.speaker.say(exercise.word)
            default: break
            }
        }
    }
}

private struct SummaryView: View {
    @Environment(AppModel.self) private var model
    let session: SessionModel
    let done: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            if let image = UIImage.named(picture: session.passed ? "1f389" : "1f4aa") {
                Image(uiImage: image).resizable().scaledToFit().frame(width: 150, height: 150).accessibilityHidden(true)
            }
            Text(title).font(.system(.largeTitle, design: .rounded).bold()).multilineTextAlignment(.center)
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if session.asked > 0 {
                HStack(spacing: 12) {
                    stat("\(Int((session.accuracy * 100).rounded()))%", "right first time")
                    stat("+\(session.xp)", "points")
                    stat("\(model.progress.streak(now: Date()))", "day streak")
                }
            }
            Spacer()
            Button("Done", action: done).buttonStyle(MainButton()).accessibilityIdentifier("done")
        }
        .padding(24)
        .readable()
    }

    private var title: String {
        if session.asked == 0 { return "Nothing to do" }
        if !session.passed { return "So close" }
        switch session.kind {
        case .lesson(let step): return step.isCheckpoint ? "Unit \(step.unit + 1) complete" : "Lesson complete"
        case .jump(let unit): return "You jumped past unit \(unit + 1)"
        default: return "Practice complete"
        }
    }

    private var message: String {
        if session.asked == 0 { return "There are no words to practice here yet." }
        if !session.passed { return "You need 16 of 20 right. Practice the unit’s words and try again." }
        return "You know \(model.progress.learnedCount) words, about \(Int(model.coverage * 100))% of what you’d hear in everyday French."
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.system(.title2, design: .rounded).bold()).foregroundStyle(Theme.blue)
            Text(label).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
        .accessibilityElement(children: .combine)
    }
}

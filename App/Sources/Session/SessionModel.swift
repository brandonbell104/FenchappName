import FrenchCore
import Observation
import SwiftUI

enum SessionKind: Hashable, Identifiable {
    /// A lesson or checkpoint on the path.
    case lesson(Step)
    /// A checkpoint taken early, to skip everything before it.
    case jump(unit: Int)
    case review, listening, speaking, tricky

    var id: Self { self }

    /// Twenty questions that must be passed, with no second tries.
    var isTest: Bool {
        switch self {
        case .lesson(let step): return step.isCheckpoint
        case .jump: return true
        default: return false
        }
    }
}

/// Runs one lesson, checkpoint or practice from the first question to the summary.
@MainActor @Observable
final class SessionModel {
    enum Phase: Equatable { case asking, answered(correct: Bool), finished }

    let kind: SessionKind
    private(set) var queue: [Exercise]
    private(set) var index = 0
    private(set) var phase: Phase = .asking
    /// Whether each word was right the first time it was asked.
    private(set) var firstTry: [Int: Bool] = [:]
    private(set) var asked = 0
    private(set) var rightFirstTime = 0
    /// Set for the rest of the session by "I can't speak now".
    private(set) var speakingOff = false
    @ObservationIgnored private var requeued: Set<Int> = []

    static let passMark = 0.8

    init(kind: SessionKind, exercises: [Exercise]) {
        self.kind = kind
        queue = exercises
        if exercises.isEmpty { phase = .finished }
    }

    var current: Exercise? { queue.indices.contains(index) ? queue[index] : nil }
    var fraction: Double { queue.isEmpty ? 1 : Double(index) / Double(queue.count) }
    var accuracy: Double { asked == 0 ? 1 : Double(rightFirstTime) / Double(asked) }
    var passed: Bool { !kind.isTest || accuracy >= Self.passMark }
    var xp: Int {
        guard passed else { return 5 }
        if case .jump = kind { return 20 }
        return kind.isTest ? 20 : min(15, 5 + rightFirstTime)
    }

    func answer(_ correct: Bool) {
        guard phase == .asking, let exercise = current else { return }
        if !requeued.contains(exercise.id) {
            asked += 1
            if correct { rightFirstTime += 1 }
            if case .match = exercise.kind {} else {
                // One miss anywhere in the session means the word still needs work.
                firstTry[exercise.word.id] = (firstTry[exercise.word.id] ?? true) && correct
            }
            if !correct && !kind.isTest {
                requeued.insert(exercise.id)
                queue.append(exercise)
            }
        }
        phase = .answered(correct: correct)
    }

    func next() {
        index += 1
        if speakingOff { while current?.isSpeaking == true { index += 1 } }
        phase = current == nil ? .finished : .asking
    }

    func skipSpeaking() {
        speakingOff = true
        index -= 1
        next()
    }
}

extension AppModel {
    func makeSession(_ kind: SessionKind) -> SessionModel {
        var builder = SessionBuilder(list: list, speaking: canSpeak)
        let now = Date()
        let stages = progress.words.mapValues(\.stage)
        let exercises: [Exercise]
        switch kind {
        case .lesson(let step) where step.isCheckpoint: exercises = builder.checkpoint(unit: step.unit)
        case .lesson(let step): exercises = builder.lesson(ids: Course.wordIDs(step: step))
        case .jump(let unit): exercises = builder.checkpoint(unit: unit)
        case .review: exercises = builder.review(ids: Array(progress.dueIDs(now: now).prefix(15)), stages: stages)
        case .tricky: exercises = builder.review(ids: progress.trickyIDs(limit: 15), stages: stages)
        case .listening: exercises = builder.listening(ids: Array(progress.words.keys.shuffled().prefix(12)))
        case .speaking: exercises = builder.speakingDrill(ids: Array(progress.words.keys.shuffled().prefix(10)))
        }
        return SessionModel(kind: kind, exercises: exercises)
    }
}

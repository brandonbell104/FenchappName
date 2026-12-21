import Foundation

/// What the learner has done with one word. Reviews are spaced further apart each time it is remembered.
public struct WordState: Codable, Equatable, Sendable {
    public var stage: Int
    public var due: Date
    public var misses: Int

    public init(stage: Int, due: Date, misses: Int = 0) { self.stage = stage; self.due = due; self.misses = misses }

    static let hour: TimeInterval = 3600
    /// Time until the next review for each stage.
    static let gaps: [TimeInterval] = [4, 24, 3 * 24, 7 * 24, 16 * 24, 35 * 24, 90 * 24, 180 * 24].map { $0 * hour }
    public static let masteredStage = 5

    public var isMastered: Bool { stage >= Self.masteredStage }

    public mutating func record(correct: Bool, now: Date) {
        if correct {
            stage = min(stage + 1, Self.gaps.count - 1)
        } else {
            stage = max(0, stage - 2)
            misses += 1
        }
        due = now.addingTimeInterval(Self.gaps[stage])
    }
}

/// Everything saved about the learner. Stored on the device only.
public struct LearnerProgress: Codable, Equatable, Sendable {
    public var version = 1
    public var words: [Int: WordState] = [:]
    /// Number of path steps finished; also the number of the next step to do.
    public var stepsDone = 0
    public var xp = 0
    /// XP earned per local calendar day, keyed yyyy-MM-dd.
    public var days: [String: Int] = [:]
    /// The learner's own memory hooks.
    public var hooks: [Int: String] = [:]
    public var starred: Set<Int> = []

    public init() {}

    public static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public var nextStep: Step { Step(number: stepsDone) }

    public var learnedCount: Int { words.count }
    public var masteredCount: Int { words.values.filter(\.isMastered).count }

    public func dueIDs(now: Date) -> [Int] {
        words.filter { $0.value.due <= now }.sorted { ($0.value.due, $0.key) < ($1.value.due, $1.key) }.map(\.key)
    }

    /// Words that were missed most and are not solid yet.
    public func trickyIDs(limit: Int) -> [Int] {
        words.filter { $0.value.misses > 0 && !$0.value.isMastered }
            .sorted { ($1.value.misses, $0.key) < ($0.value.misses, $1.key) }.prefix(limit).map(\.key)
    }

    public mutating func addXP(_ amount: Int, now: Date, calendar: Calendar = .current) {
        xp += amount
        days[Self.dayKey(now, calendar: calendar), default: 0] += amount
    }

    public func xp(on date: Date, calendar: Calendar = .current) -> Int { days[Self.dayKey(date, calendar: calendar)] ?? 0 }

    /// Consecutive days with practice, ending today, or yesterday if today has not been started.
    public func streak(now: Date, calendar: Calendar = .current) -> Int {
        var day = now
        if xp(on: day, calendar: calendar) == 0 {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        while xp(on: day, calendar: calendar) > 0, let previous = calendar.date(byAdding: .day, value: -1, to: day) {
            count += 1
            day = previous
        }
        return count
    }

    /// Records the results of a session. `results` holds whether each word was right on the first try.
    public mutating func record(results: [Int: Bool], now: Date) {
        for (id, correct) in results {
            if var state = words[id] {
                state.record(correct: correct, now: now)
                words[id] = state
            } else {
                // New words come back after a few hours if they were hard, tomorrow if not.
                words[id] = WordState(stage: correct ? 1 : 0, due: now.addingTimeInterval(WordState.gaps[correct ? 1 : 0]),
                                      misses: correct ? 0 : 1)
            }
        }
    }

    public mutating func finish(_ step: Step) {
        stepsDone = max(stepsDone, step.number + 1)
    }

    /// Skips ahead after passing a unit's checkpoint. Earlier words count as known, with reviews
    /// spread over the coming month so they do not all arrive at once.
    public mutating func jump(past unit: Int, now: Date) {
        for id in 1...Course.wordIDs(unit: unit).upperBound where words[id] == nil {
            words[id] = WordState(stage: 3, due: now.addingTimeInterval(Double(3 + id % 28) * 24 * WordState.hour))
        }
        finish(Step(unit: unit, index: Course.lessonsPerUnit))
    }
}

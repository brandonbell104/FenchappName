import Foundation

/// The path: 2,000 words in 100 units of 20. Each unit is four lessons of five new words, then a checkpoint.
public enum Course {
    public static let wordsPerLesson = 5
    public static let lessonsPerUnit = 4
    public static let wordsPerUnit = wordsPerLesson * lessonsPerUnit
    public static let stepsPerUnit = lessonsPerUnit + 1

    public static func unitCount(words: Int) -> Int { words / wordsPerUnit }

    public static func wordIDs(unit: Int) -> ClosedRange<Int> {
        (unit * wordsPerUnit + 1)...((unit + 1) * wordsPerUnit)
    }

    public static func wordIDs(step: Step) -> ClosedRange<Int> {
        if step.isCheckpoint { return wordIDs(unit: step.unit) }
        let first = step.unit * wordsPerUnit + step.index * wordsPerLesson + 1
        return first...(first + wordsPerLesson - 1)
    }
}

/// One stop on the path. `index` 0...3 are lessons, 4 is the checkpoint.
public struct Step: Hashable, Codable, Identifiable, Sendable {
    public let unit: Int
    public let index: Int
    public init(unit: Int, index: Int) { self.unit = unit; self.index = index }
    public init(number: Int) { self.init(unit: number / Course.stepsPerUnit, index: number % Course.stepsPerUnit) }
    /// Position along the whole path.
    public var number: Int { unit * Course.stepsPerUnit + index }
    public var id: Int { number }
    public var isCheckpoint: Bool { index == Course.lessonsPerUnit }
}

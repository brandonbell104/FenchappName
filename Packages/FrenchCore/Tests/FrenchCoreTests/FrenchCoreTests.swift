import XCTest
@testable import FrenchCore

/// Fixed-seed generator so that failures can be reproduced.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

final class FrenchCoreTests: XCTestCase {
    static let list: WordList = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try! WordList(data: Data(contentsOf: root.appendingPathComponent("App/Resources/words.json")))
    }()
    var list: WordList { Self.list }
    func word(_ fr: String) -> Word { list.words.first { $0.fr == fr }! }

    // MARK: The word list that ships in the app

    func testShipsExactlyTwoThousandRankedWords() {
        XCTAssertEqual(list.words.count, 2000)
        XCTAssertEqual(list.words.map(\.id), Array(1...2000))
        XCTAssertEqual(Set(list.words.map(\.fr)).count, 2000)
        XCTAssertEqual(Course.unitCount(words: 2000), 100)
    }

    func testEveryWordIsComplete() {
        var coverage = 0.0
        for w in list.words {
            XCTAssertFalse(w.en.isEmpty, w.fr)
            XCTAssertFalse(w.ipa.isEmpty, w.fr)
            XCTAssertFalse(w.say.isEmpty, w.fr)
            XCTAssertFalse(w.s.isEmpty, "\(w.fr) has no sentence")
            XCTAssertGreaterThanOrEqual(w.cov, coverage)
            coverage = w.cov
            for s in w.s {
                XCTAssertTrue(s.tiles.indices.contains(s.t), s.fr)
                XCTAssertTrue(s.blanked.contains("_____"), s.fr)
                XCTAssertFalse(s.en.isEmpty)
            }
        }
        XCTAssertGreaterThan(coverage, 0.8)
        XCTAssertLessThan(coverage, 1)
    }

    // MARK: Sessions

    func testEveryLessonAndCheckpointIsSolvable() {
        for unit in 0..<100 {
            for speaking in [true, false] {
                var b = SessionBuilder(list: list, speaking: speaking, rng: SeededRandom(state: UInt64(unit)))
                for index in 0..<Course.lessonsPerUnit {
                    let ids = Course.wordIDs(step: Step(unit: unit, index: index))
                    let lesson = b.lesson(ids: ids)
                    check(lesson)
                    XCTAssertEqual(lesson.filter { $0.kind == .intro }.map(\.word.id).sorted(), Array(ids))
                    XCTAssertEqual(Set(lesson.filter(\.isGraded).map(\.word.id)), Set(ids))
                    if !speaking { XCTAssertFalse(lesson.contains(where: \.isSpeaking)) }
                }
                let test = b.checkpoint(unit: unit)
                check(test)
                XCTAssertEqual(test.map(\.word.id).sorted(), Array(Course.wordIDs(unit: unit)))
            }
        }
    }

    func check(_ exercises: [Exercise]) {
        XCTAssertEqual(Set(exercises.map(\.id)).count, exercises.count)
        for e in exercises {
            switch e.kind {
            case .listen(let o), .picture(let o), .recall(let o):
                XCTAssertEqual(o.count, 4, e.word.fr)
                XCTAssertEqual(o.filter { $0 == e.word }.count, 1)
                XCTAssertEqual(Set(o.map(\.shortMeaning)).count, 4, "\(o.map(\.shortMeaning))")
                if case .picture = e.kind { XCTAssertEqual(Set(o.map(\.pic)).count, 4) }
            case .blank(let s, let o):
                XCTAssertEqual(Set(o).count, 4)
                XCTAssertTrue(o.contains(s.target))
            case .build(let s, let tiles):
                var left = tiles
                for t in s.tiles { left.remove(at: left.firstIndex(of: t)!) }
                XCTAssertFalse(left.isEmpty)
            case .match(let words): XCTAssertEqual(words.count, 5)
            case .intro, .speakWord, .speakSentence: break
            }
        }
    }

    func testReviewCoversEveryRequestedWord() {
        var b = SessionBuilder(list: list, speaking: true, rng: SeededRandom(state: 7))
        let ids = [3, 90, 412, 1999, 2000]
        let review = b.review(ids: ids, stages: [3: 0, 90: 2, 412: 3, 1999: 5, 2000: 7])
        XCTAssertEqual(review.map(\.word.id), ids)
        check(review)
    }

    // MARK: Steps

    func testSteps() {
        XCTAssertEqual(Course.wordIDs(step: Step(unit: 0, index: 0)), 1...5)
        XCTAssertEqual(Course.wordIDs(step: Step(unit: 99, index: 3)), 1996...2000)
        XCTAssertEqual(Course.wordIDs(step: Step(unit: 1, index: 4)), 21...40)
        for n in 0..<500 { XCTAssertEqual(Step(number: n).number, n) }
    }

    // MARK: Progress

    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

    func testSpacingGrowsAndMissesBringWordsBack() {
        var s = WordState(stage: 1, due: now)
        var last: TimeInterval = 0
        for _ in 0..<6 {
            s.record(correct: true, now: now)
            let gap = s.due.timeIntervalSince(now)
            XCTAssertGreaterThan(gap, last)
            last = gap
        }
        XCTAssertTrue(s.isMastered)
        for _ in 0..<5 { s.record(correct: true, now: now) }
        s.record(correct: false, now: now)
        XCTAssertLessThan(s.due.timeIntervalSince(now), last)
        XCTAssertEqual(s.misses, 1)
        for _ in 0..<9 { s.record(correct: false, now: now) }
        XCTAssertEqual(s.stage, 0)
    }

    func testRecordAndDue() {
        var p = LearnerProgress()
        p.record(results: [1: true, 2: false], now: now)
        XCTAssertEqual(p.dueIDs(now: now), [])
        XCTAssertEqual(p.dueIDs(now: now.addingTimeInterval(5 * 3600)), [2])
        XCTAssertEqual(p.dueIDs(now: now.addingTimeInterval(25 * 3600)), [2, 1])
        XCTAssertEqual(p.trickyIDs(limit: 5), [2])
    }

    func testStreak() {
        var p = LearnerProgress()
        XCTAssertEqual(p.streak(now: now, calendar: utc), 0)
        let day: TimeInterval = 86400
        for d in [-3.0, -2, -1] { p.addXP(10, now: now.addingTimeInterval(d * day), calendar: utc) }
        XCTAssertEqual(p.streak(now: now, calendar: utc), 3, "today not started yet keeps the streak")
        p.addXP(10, now: now, calendar: utc)
        XCTAssertEqual(p.streak(now: now, calendar: utc), 4)
        XCTAssertEqual(p.streak(now: now.addingTimeInterval(2 * day), calendar: utc), 0)
        XCTAssertEqual(p.xp, 40)
    }

    func testJumpMarksEarlierWordsAndKeepsRealProgress() {
        var p = LearnerProgress()
        p.record(results: [1: false], now: now)
        p.jump(past: 4, now: now)
        XCTAssertEqual(p.learnedCount, 100)
        XCTAssertEqual(p.words[1]?.stage, 0)
        XCTAssertEqual(p.nextStep, Step(unit: 5, index: 0))
        XCTAssertLessThan(p.dueIDs(now: now.addingTimeInterval(5 * 86400)).count, 20)
        p.finish(Step(unit: 0, index: 0))
        XCTAssertEqual(p.nextStep.unit, 5, "replaying an old lesson must not move the path back")
    }

    func testProgressSurvivesSaving() throws {
        var p = LearnerProgress()
        p.record(results: [1: true, 77: false], now: now)
        p.hooks[5] = "l'été"
        p.starred = [9]
        p.addXP(15, now: now)
        XCTAssertEqual(try JSONDecoder().decode(LearnerProgress.self, from: JSONEncoder().encode(p)), p)
    }

    // MARK: Speech

    func testHomophonesPass() {
        XCTAssertTrue(SpeechCheck.matches(word: word("vert"), heard: ["Verre"], list: list))
        XCTAssertTrue(SpeechCheck.matches(word: word("deux"), heard: ["2"], list: list))
        XCTAssertTrue(SpeechCheck.matches(word: word("cœur"), heard: ["le Coeur"], list: list))
        XCTAssertTrue(SpeechCheck.matches(word: word("est-ce que"), heard: ["Est-ce que"], list: list))
        XCTAssertFalse(SpeechCheck.matches(word: word("chien"), heard: ["chat", "chanson"], list: list))
        XCTAssertFalse(SpeechCheck.matches(word: word("chien"), heard: [""], list: list))
        XCTAssertFalse(SpeechCheck.matches(word: word("chien"), heard: [], list: list))
    }

    func testSentenceScoring() {
        let s = Sentence(fr: "Il fait froid ce soir.", en: "It's cold this evening.", t: 1)
        XCTAssertTrue(SpeechCheck.passes(SpeechCheck.heardTiles(sentence: s, heard: ["il fait froid ce soir"], list: list)))
        XCTAssertEqual(SpeechCheck.heardTiles(sentence: s, heard: ["il fait chaud ce soir"], list: list), [true, true, false, true, true])
        XCTAssertFalse(SpeechCheck.passes(SpeechCheck.heardTiles(sentence: s, heard: ["bonjour"], list: list)))
        XCTAssertFalse(SpeechCheck.passes(SpeechCheck.heardTiles(sentence: s, heard: [], list: list)))
        let e = Sentence(fr: "J’ai besoin d’aide !", en: "I need help!", t: 1)
        XCTAssertEqual(e.tiles, ["J’ai", "besoin", "d’aide"])
        XCTAssertTrue(SpeechCheck.passes(SpeechCheck.heardTiles(sentence: e, heard: ["J'ai besoin d'aide"], list: list)))
        XCTAssertEqual(e.blanked, "J’ai _____ d’aide !")
    }
}

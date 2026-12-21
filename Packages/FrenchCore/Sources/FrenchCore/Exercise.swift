import Foundation

public struct Exercise: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Meet a new word.
        case intro
        /// Hear the word, choose its meaning.
        case listen(options: [Word])
        /// Hear the word, choose its picture.
        case picture(options: [Word])
        /// See the meaning, choose the French.
        case recall(options: [Word])
        /// Choose the missing word in a sentence.
        case blank(Sentence, options: [String])
        /// Put a sentence together from tiles.
        case build(Sentence, tiles: [String])
        /// Say the word aloud.
        case speakWord
        /// Say a sentence aloud.
        case speakSentence(Sentence)
        /// Pair French words with their meanings.
        case match([Word])
    }

    public let id: Int
    public let word: Word
    public let kind: Kind

    public var isSpeaking: Bool {
        switch kind {
        case .speakWord, .speakSentence: return true
        default: return false
        }
    }

    public var isGraded: Bool { kind != .intro }
}

struct AnyRandom: RandomNumberGenerator {
    var base: any RandomNumberGenerator
    mutating func next() -> UInt64 { base.next() }
}

/// Builds the exercises for lessons, checkpoints and reviews.
public struct SessionBuilder {
    let list: WordList
    let speaking: Bool
    var rng: AnyRandom
    private var nextID = 0

    public init(list: WordList, speaking: Bool, rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.list = list; self.speaking = speaking; self.rng = AnyRandom(base: rng)
    }

    // MARK: Sessions

    /// Five new words: meet each one, then hear it, recall it, use it and say it.
    public mutating func lesson(ids: ClosedRange<Int>) -> [Exercise] {
        let w = ids.map { list[$0] }
        var out: [Exercise] = []
        func pick(_ i: Int) -> Word { w[i % w.count] }
        out.append(make(pick(0), .intro))
        out.append(make(pick(1), .intro))
        out.append(hear(pick(0)))
        out.append(recall(pick(1)))
        out.append(make(pick(2), .intro))
        out.append(hear(pick(2)))
        out.append(blank(pick(0)))
        out.append(make(pick(3), .intro))
        out.append(make(pick(4), .intro))
        out.append(hear(pick(3)))
        out.append(recall(pick(4)))
        out.append(say(pick(1), sentence: false))
        out.append(make(pick(0), .match(w.shuffled(using: &rng))))
        out.append(build(pick(2)))
        out.append(blank(pick(3)))
        out.append(say(pick(4), sentence: true))
        out.append(build(pick(1)))
        out.append(blank(pick(4)))
        return out
    }

    /// One question on each of the unit's twenty words.
    public mutating func checkpoint(unit: Int) -> [Exercise] {
        var words = Course.wordIDs(unit: unit).map { list[$0] }
        words.shuffle(using: &rng)
        return words.enumerated().map { i, w in
            switch i % 4 {
            case 0: return hear(w)
            case 1: return recall(w)
            case 2: return blank(w)
            default: return build(w)
            }
        }
    }

    /// Reviews ask more of words that are better known.
    public mutating func review(ids: [Int], stages: [Int: Int]) -> [Exercise] {
        var out: [Exercise] = []
        for (i, id) in ids.enumerated() {
            let w = list[id], stage = stages[id] ?? 0
            if stage <= 1 {
                out.append(i % 2 == 0 ? hear(w) : recall(w))
            } else {
                switch i % 4 {
                case 0: out.append(blank(w))
                case 1: out.append(build(w))
                case 2: out.append(say(w, sentence: stage >= 3))
                default: out.append(recall(w))
                }
            }
        }
        return out
    }

    /// Listening only, for practice on the go.
    public mutating func listening(ids: [Int]) -> [Exercise] { ids.map { hear(list[$0]) } }

    /// Speaking only. The caller must check that speaking is available.
    public mutating func speakingDrill(ids: [Int]) -> [Exercise] {
        ids.enumerated().map { i, id in
            let w = list[id]
            return i % 2 == 1 && !w.s.isEmpty ? make(w, .speakSentence(w.s[0])) : make(w, .speakWord)
        }
    }

    // MARK: Exercises

    private mutating func make(_ word: Word, _ kind: Exercise.Kind) -> Exercise {
        nextID += 1
        return Exercise(id: nextID, word: word, kind: kind)
    }

    private mutating func hear(_ w: Word) -> Exercise {
        if !w.pic.isEmpty, Bool.random(using: &rng) {
            let others = distractors(for: w, count: 3) { !$0.pic.isEmpty }
            if others.count == 3 { return make(w, .picture(options: ([w] + others).shuffled(using: &rng))) }
        }
        return make(w, .listen(options: ([w] + distractors(for: w, count: 3)).shuffled(using: &rng)))
    }

    private mutating func recall(_ w: Word) -> Exercise {
        make(w, .recall(options: ([w] + distractors(for: w, count: 3)).shuffled(using: &rng)))
    }

    private mutating func blank(_ w: Word) -> Exercise {
        guard let s = w.s.randomElement(using: &rng) else { return recall(w) }
        var options = [s.target]
        for other in distractors(for: w, count: 12, where: { $0.pos == w.pos }) where options.count < 4 {
            guard let form = other.s.first?.target else { continue }
            let first = s.t == 0 ? form.prefix(1).uppercased() : form.prefix(1).lowercased()
            let candidate = first + String(form.dropFirst())
            let taken = options.contains { SpeechCheck.fold($0) == SpeechCheck.fold(candidate) }
            if !taken && !s.tiles.contains(candidate) { options.append(candidate) }
        }
        return options.count == 4 ? make(w, .blank(s, options: options.shuffled(using: &rng))) : recall(w)
    }

    private mutating func build(_ w: Word) -> Exercise {
        guard let s = w.s.filter({ (2...8).contains($0.tiles.count) }).randomElement(using: &rng) else { return recall(w) }
        var tiles = s.tiles
        var extra = distractors(for: w, count: 8).compactMap { $0.s.first?.target.lowercased() }
            .filter { word in !tiles.contains { SpeechCheck.fold($0) == SpeechCheck.fold(word) } }
        extra = Array(Set(extra)).sorted()
        extra.shuffle(using: &rng)
        tiles += extra.prefix(tiles.count <= 4 ? 3 : 2)
        return make(w, .build(s, tiles: tiles.shuffled(using: &rng)))
    }

    private mutating func say(_ w: Word, sentence: Bool) -> Exercise {
        guard speaking else { return sentence ? build(w) : hear(w) }
        if sentence, let s = w.s.first(where: { $0.tiles.count <= 7 }) { return make(w, .speakSentence(s)) }
        return make(w, .speakWord)
    }

    /// Wrong answers of a similar difficulty that could not also be right.
    mutating func distractors(for w: Word, count: Int, where allowed: (Word) -> Bool = { _ in true }) -> [Word] {
        var out: [Word] = []
        for radius in [60, 250, list.words.count] {
            let low = max(1, w.id - radius), high = min(list.words.count, max(w.id + radius, 80))
            for id in (low...high).shuffled(using: &rng) {
                let c = list[id]
                if out.count == count { return out }
                if allowed(c) && !c.clashes(with: w) && !out.contains(where: { $0.clashes(with: c) }) { out.append(c) }
            }
        }
        return out
    }
}

import Foundation

/// An example sentence. Sentences with an `id` come from Tatoeba (CC BY 2.0 FR).
public struct Sentence: Codable, Hashable, Sendable {
    public let fr: String
    public let en: String
    /// Index into `tiles` of the word being taught.
    public let t: Int
    public let id: Int?
    public let by: String?

    public init(fr: String, en: String, t: Int, id: Int? = nil, by: String? = nil) {
        self.fr = fr; self.en = en; self.t = t; self.id = id; self.by = by
    }

    /// The sentence split into word tiles without punctuation. Must match `tiles()` in tools/build_content.py.
    public var tiles: [String] { Sentence.tiles(in: fr) }

    /// The taught word as it appears in this sentence ("suis" for "être").
    public var target: String { tiles[t] }

    static let edge = CharacterSet(charactersIn: ".,;:!?…«»\"“”()–—")

    public static func tiles(in text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace })
            .map { String($0).trimmingCharacters(in: edge) }
            .filter { !$0.isEmpty && $0 != "-" }
    }

    /// The sentence with the taught word replaced by a blank, punctuation kept.
    public var blanked: String {
        var index = -1
        return fr.split(whereSeparator: { $0.isWhitespace }).map { chunk -> String in
            let core = String(chunk).trimmingCharacters(in: Self.edge)
            guard !core.isEmpty, core != "-" else { return String(chunk) }
            index += 1
            return index == t ? String(chunk).replacingOccurrences(of: core, with: "_____") : String(chunk)
        }.joined(separator: " ")
    }
}

/// One of the 2,000 words. `id` is its frequency rank, 1 being the most used.
public struct Word: Codable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let fr: String
    public let en: String
    public let pos: String
    public let g: String
    public let art: String
    public let ipa: String
    public let say: String
    public let pic: String
    public let hook: String
    /// Other spellings that sound identical, used to score speech fairly.
    public let alt: [String]
    /// Share of everyday spoken French covered by words 1...id.
    public let cov: Double
    public let s: [Sentence]

    public init(id: Int, fr: String, en: String, pos: String = "noun", g: String = "", art: String = "", ipa: String = "",
                say: String = "", pic: String = "", hook: String = "", alt: [String] = [], cov: Double = 0, s: [Sentence] = []) {
        self.id = id; self.fr = fr; self.en = en; self.pos = pos; self.g = g; self.art = art; self.ipa = ipa
        self.say = say; self.pic = pic; self.hook = hook; self.alt = alt; self.cov = cov; self.s = s
    }

    /// The word as a learner should memorise it: nouns carry their article.
    public var display: String {
        if art.isEmpty { return fr }
        return art.hasSuffix("’") ? art + fr : art + " " + fr
    }

    /// Text handed to the voice. "le/la" is not speakable, so those nouns are spoken bare.
    public var spoken: String { art.contains("/") ? fr : display }

    public var genderLabel: String {
        switch g {
        case "m": return "masculine"
        case "f": return "feminine"
        default: return art == "l’" || art == "le/la" ? "masculine or feminine" : ""
        }
    }

    /// The first, main meaning, short enough for an answer button.
    public var shortMeaning: String {
        if en.hasPrefix("\"") { return en }
        let first = en.split(separator: ";").first.map(String.init) ?? en
        return first.trimmingCharacters(in: .whitespaces)
    }

    private static let filler: Set<String> = ["to", "the", "a", "an", "of", "for", "be", "se", "s", "in", "on", "at", "informal",
                                              "formal", "plural", "masculine", "feminine", "casual", "slang", "or", "and", "one"]

    var meaningWords: Set<String> {
        Set(en.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
    }

    /// True when the two words could both be defended as the right answer.
    public func clashes(with other: Word) -> Bool {
        if id == other.id || fr == other.fr || alt.contains(other.fr) || other.alt.contains(fr) { return true }
        if !pic.isEmpty && pic == other.pic { return true }
        let mine = meaningWords.subtracting(Self.filler), theirs = other.meaningWords.subtracting(Self.filler)
        // Little words ("le", "à") are nothing but filler, so for them every shared word counts.
        if mine.isEmpty || theirs.isEmpty { return !meaningWords.isDisjoint(with: other.meaningWords) }
        return !mine.isDisjoint(with: theirs)
    }
}

public struct WordList: Sendable {
    public let words: [Word]
    /// Maps every spelling to a key shared by everything that sounds the same.
    let soundKey: [String: String]

    public init(words: [Word]) {
        self.words = words
        var keys: [String: String] = [:]
        for w in words {
            let key = keys[SpeechCheck.fold(w.fr)] ?? SpeechCheck.fold(w.fr)
            for spelling in [w.fr] + w.alt where keys[SpeechCheck.fold(spelling)] == nil {
                keys[SpeechCheck.fold(spelling)] = key
            }
        }
        soundKey = keys
    }

    public init(data: Data) throws {
        self.init(words: try JSONDecoder().decode([Word].self, from: data))
    }

    public subscript(id: Int) -> Word { words[id - 1] }
}

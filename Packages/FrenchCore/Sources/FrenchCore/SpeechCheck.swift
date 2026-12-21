import Foundation

/// Decides whether what the recogniser heard matches the target. French is full of words that sound
/// identical (vert, verre, vers), so spellings are compared by sound, never by letters.
public enum SpeechCheck {
    static let digits = ["0": "zero", "1": "un", "2": "deux", "3": "trois", "4": "quatre", "5": "cinq", "6": "six", "7": "sept",
                         "8": "huit", "9": "neuf", "10": "dix", "11": "onze", "12": "douze", "20": "vingt", "100": "cent",
                         "1000": "mille"]

    public static func fold(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "œ", with: "oe")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "fr_FR"))
    }

    public static func tokens(_ s: String) -> [String] {
        fold(s).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { digits[String($0)] ?? String($0) }
    }

    static func sounds(_ s: String, _ list: WordList) -> [String] { tokens(s).map { list.soundKey[$0] ?? $0 } }

    /// A single word passes if it is heard anywhere in any of the recogniser's guesses.
    public static func matches(word: Word, heard: [String], list: WordList) -> Bool {
        let targets = ([word.fr] + word.alt).map { sounds($0, list) }
        return heard.contains { guess in
            let h = sounds(guess, list)
            return targets.contains { t in
                !t.isEmpty && h.count >= t.count && (0...(h.count - t.count)).contains { Array(h[$0..<($0 + t.count)]) == t }
            }
        }
    }

    /// For each tile of the sentence, whether it was heard, in order, in the best guess.
    public static func heardTiles(sentence: Sentence, heard: [String], list: WordList) -> [Bool] {
        let tiles = sentence.tiles.map { sounds($0, list) }
        let flat = tiles.enumerated().flatMap { i, parts in parts.map { (i, $0) } }
        var best = [Bool](repeating: false, count: tiles.count)
        var bestCount = -1
        for guess in heard {
            let hits = commonSubsequence(flat.map(\.1), sounds(guess, list))
            var tileHits = [Int](repeating: 0, count: tiles.count)
            for h in hits { tileHits[flat[h].0] += 1 }
            // Tiny elided words (l', d') are often swallowed; half a tile is enough.
            let result = tiles.indices.map { !tiles[$0].isEmpty && tileHits[$0] * 2 >= tiles[$0].count }
            let count = result.filter { $0 }.count
            if count > bestCount { best = result; bestCount = count }
        }
        return best
    }

    public static func passes(_ heardTiles: [Bool]) -> Bool {
        !heardTiles.isEmpty && Double(heardTiles.filter { $0 }.count) >= 0.7 * Double(heardTiles.count)
    }

    /// Indices into `a` that belong to the longest common subsequence with `b`.
    static func commonSubsequence(_ a: [String], _ b: [String]) -> [Int] {
        var length = [[Int]](repeating: [Int](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                length[i][j] = a[i] == b[j] ? length[i + 1][j + 1] + 1 : max(length[i + 1][j], length[i][j + 1])
            }
        }
        var i = 0, j = 0, out: [Int] = []
        while i < a.count && j < b.count {
            if a[i] == b[j] { out.append(i); i += 1; j += 1 } else if length[i + 1][j] >= length[i][j + 1] { i += 1 } else { j += 1 }
        }
        return out
    }
}

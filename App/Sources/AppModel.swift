import FrenchCore
import Observation
import SwiftUI

/// The learner's saved state and the services every screen shares.
@MainActor @Observable
final class AppModel {
    let list: WordList
    private(set) var progress: LearnerProgress
    var settings: Settings { didSet { if settings != oldValue { save(); speaker.settings = settings } } }
    let pictures: PictureStore
    @ObservationIgnored let speaker = Speaker()
    @ObservationIgnored let listener = SpeechListener()
    /// Set when saved progress could not be written, so the learner is told rather than losing it silently.
    var saveFailed = false

    /// Launch flag used by the UI tests and screenshots only.
    static let isUITest = ProcessInfo.processInfo.arguments.contains("-uitest")

    private struct SaveFile: Codable {
        var progress: LearnerProgress
        var settings: Settings
    }

    @ObservationIgnored private let fileURL: URL

    init() {
        let url = Bundle.main.url(forResource: "words", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url), let list = try? WordList(data: data) else {
            fatalError("words.json is missing from the app bundle")   // checked by CI on every build
        }
        self.list = list

        let folder = URL.applicationSupportDirectory.appending(path: Self.isUITest ? "UITest" : "DeuxMille")
        if Self.isUITest { try? FileManager.default.removeItem(at: folder) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appending(path: "progress.json")
        pictures = PictureStore(folder: folder.appending(path: "Pictures"))

        if let data = try? Data(contentsOf: fileURL) {
            if let saved = try? JSONDecoder().decode(SaveFile.self, from: data) {
                progress = saved.progress
                settings = saved.settings
            } else {
                // Never overwrite a file we cannot read; keep it beside the new one.
                let backup = folder.appending(path: "progress-unreadable-\(Int(Date().timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: fileURL, to: backup)
                progress = LearnerProgress()
                settings = Settings()
            }
        } else {
            progress = LearnerProgress()
            settings = Settings()
        }
        if ProcessInfo.processInfo.arguments.contains("-demo") { loadDemo() }
        speaker.settings = settings
    }

    // MARK: Changes

    func complete(_ session: SessionKind, results: [Int: Bool], xp: Int, passed: Bool) {
        let now = Date()
        progress.record(results: results, now: now)
        progress.addXP(xp, now: now)
        if passed {
            switch session {
            case .lesson(let step): progress.finish(step)
            case .jump(let unit): progress.jump(past: unit, now: now)
            case .review, .listening, .speaking, .tricky: break
            }
        }
        save()
    }

    func setHook(_ text: String, for word: Word) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        progress.hooks[word.id] = trimmed.isEmpty || trimmed == word.hook ? nil : String(trimmed.prefix(300))
        save()
    }

    func toggleStar(_ word: Word) {
        if progress.starred.remove(word.id) == nil { progress.starred.insert(word.id) }
        save()
    }

    func eraseEverything() {
        progress = LearnerProgress()
        pictures.removeAll()
        save()
    }

    private func save() {
        do {
            try JSONEncoder().encode(SaveFile(progress: progress, settings: settings)).write(to: fileURL, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    // MARK: Reading

    func hook(for word: Word) -> String { progress.hooks[word.id] ?? word.hook }

    /// Share of spoken French covered by the words learned so far.
    var coverage: Double {
        var previous = 0.0, total = 0.0
        for w in list.words {
            if progress.words[w.id] != nil { total += w.cov - previous }
            previous = w.cov
        }
        return total
    }

    var canSpeak: Bool { settings.speakingExercises && listener.isAvailable }

    private func loadDemo() {
        let now = Date()
        progress = LearnerProgress()
        for unit in 0..<6 { progress.jump(past: unit, now: now) }
        for id in 1...120 {
            progress.words[id] = WordState(stage: id < 60 ? 6 : id % 5 + 1, due: now.addingTimeInterval(Double(id % 9 - 2) * 40_000),
                                           misses: id % 11 == 0 ? 2 : 0)
        }
        progress.finish(Step(unit: 6, index: 1))
        for (i, xp) in [32, 45, 20, 28, 51, 24, 38, 40, 22].enumerated() {
            progress.addXP(xp, now: now.addingTimeInterval(Double(-i) * 86_400))
        }
        settings.onboarded = true
    }
}

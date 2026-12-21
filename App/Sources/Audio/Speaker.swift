import AVFoundation
import FrenchCore

/// Says French words and sentences. Uses a recording from the Audio folder when the app ships
/// one, and the best French voice on the device otherwise.
@MainActor
final class Speaker {
    var settings = Settings()
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?

    static var frenchVoices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "fr-FR" && !$0.identifier.contains("eloquence") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { ($1.quality.rawValue, $0.name) < ($0.quality.rawValue, $1.name) }
    }

    static func recording(word id: Int) -> URL? { recording(String(format: "w%04d", id)) }
    static func recording(word id: Int, sentence: Int) -> URL? { recording(String(format: "s%04d-%d", id, sentence)) }

    private static func recording(_ name: String) -> URL? {
        for type in ["m4a", "mp3"] {
            if let url = Bundle.main.url(forResource: name, withExtension: type, subdirectory: "Audio") { return url }
        }
        return nil
    }

    func say(_ word: Word, slow: Bool = false) {
        play(Self.recording(word: word.id), text: word.spoken, slow: slow)
    }

    func say(_ sentence: Sentence, of word: Word, slow: Bool = false) {
        let url = word.s.firstIndex(of: sentence).flatMap { Self.recording(word: word.id, sentence: $0) }
        play(url, text: sentence.fr, slow: slow)
    }

    func say(text: String) { play(nil, text: text, slow: false) }

    func stop() {
        player?.stop()
        player = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    private func play(_ url: URL?, text: String, slow: Bool) {
        stop()
        let session = AVAudioSession.sharedInstance()
        // .playback so that lessons are heard with the ring switch on silent.
        try? session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? session.setActive(true)
        let slow = slow || settings.slowVoice

        if let url, let player = try? AVAudioPlayer(contentsOf: url) {
            player.enableRate = true
            player.rate = slow ? 0.7 : 1
            player.play()
            self.player = player
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = settings.voiceID.flatMap(AVSpeechSynthesisVoice.init(identifier:))
            ?? Self.frenchVoices.first ?? AVSpeechSynthesisVoice(language: "fr-FR")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * (slow ? 0.6 : 0.88)
        synthesizer.speak(utterance)
    }
}

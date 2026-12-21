import AVFoundation
import Observation
import Speech

/// Listens through the microphone and reports what was heard in French.
@MainActor @Observable
final class SpeechListener {
    enum State: Equatable {
        case idle, listening
        case failed(String)
        /// Microphone or speech recognition was refused.
        case denied
    }

    private(set) var state: State = .idle
    /// The recogniser's guesses so far, best first.
    private(set) var heard: [String] = []

    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR"))
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var onDeviceFailed = false
    @ObservationIgnored private var run = 0

    /// False when the device has no French recogniser at all.
    var isAvailable: Bool { recognizer != nil }

    /// Asks for permission if needed, then listens until `stop`, silence or a few seconds pass.
    /// `finished` runs once, with everything heard.
    func start(expecting phrases: [String], limit: Double, matched: @escaping ([String]) -> Bool, finished: @escaping ([String]) -> Void) {
        guard state != .listening else { return }
        run += 1
        let current = run
        heard = []
        state = .listening
        Task {
            guard await Self.requestPermissions() else {
                if current == run { state = .denied }
                return
            }
            guard current == run, state == .listening else { return }
            begin(current, phrases, limit, matched, finished)
        }
    }

    func cancel() {
        run += 1
        tearDown()
        state = .idle
    }

    /// Ends the recording and lets the recogniser finish with what it has.
    func stop() {
        guard state == .listening else { return }
        engine?.stop()
        request?.endAudio()
    }

    private func begin(_ current: Int, _ phrases: [String], _ limit: Double, _ matched: @escaping ([String]) -> Bool,
                       _ finished: @escaping ([String]) -> Void) {
        guard let recognizer, recognizer.isAvailable else {
            state = .failed("Speech recognition isn’t available right now.")
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.contextualStrings = phrases
        // Keep audio on the device whenever the device can do French by itself.
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition && !onDeviceFailed
        let engine = AVAudioEngine()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            guard session.isInputAvailable, engine.inputNode.outputFormat(forBus: 0).sampleRate > 0 else {
                state = .failed("No microphone was found.")
                return
            }
            Self.connect(engine, to: request)
            engine.prepare()
            try engine.start()
        } catch {
            state = .failed("The microphone couldn’t start. Another app may be using it.")
            return
        }
        self.engine = engine
        self.request = request

        func finish() {
            guard current == run else { return }
            run += 1
            let result = heard
            tearDown()
            state = .idle
            finished(result)
        }

        task = Self.recognize(recognizer, request) { [weak self] guesses, isFinal, failed in
            Task { @MainActor in
                guard let self, current == self.run else { return }
                if let guesses, !guesses.isEmpty { self.heard = guesses }
                if failed && self.heard.isEmpty && request.requiresOnDeviceRecognition { self.onDeviceFailed = true }
                if isFinal || failed || matched(self.heard) { finish() }
            }
        }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(limit))
            guard !Task.isCancelled, let self, current == self.run else { return }
            self.stop()
            // The final result normally arrives at once; do not wait for ever if it does not.
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func tearDown() {
        timeout?.cancel()
        timeout = nil
        task?.cancel()
        task = nil
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        engine = nil
        request = nil
    }

    // The callbacks below arrive on audio and recogniser threads, so they are kept off the main actor.

    nonisolated private static func connect(_ engine: AVAudioEngine, to request: SFSpeechAudioBufferRecognitionRequest) {
        let node = engine.inputNode
        node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
        }
    }

    nonisolated private static func recognize(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechRecognitionRequest,
                                              _ update: @escaping @Sendable ([String]?, Bool, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            update(result?.transcriptions.map(\.formattedString), result?.isFinal ?? false, error != nil)
        }
    }

    nonisolated private static func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}

import FrenchCore
import SwiftUI

extension View {
    /// Marks the next right control so that the UI tests can finish a lesson. Does nothing for learners.
    @ViewBuilder func answerMark(_ isRight: Bool) -> some View {
        if AppModel.isUITest && isRight { accessibilityIdentifier("correct") } else { self }
    }
}

struct QuestionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(.title2, design: .rounded).bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Meet a word

struct IntroView: View {
    @Environment(AppModel.self) private var model
    let word: Word
    let next: () -> Void

    var body: some View {
        let hook = model.hook(for: word)
        VStack(spacing: 18) {
            Text("New word").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.red)
            WordPicture(word: word)
            VStack(spacing: 6) {
                Text(word.display).font(.system(size: 42, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(2)
                    .multilineTextAlignment(.center)
                SoundLine(word: word)
            }
            Text(word.en).font(.title3).multilineTextAlignment(.center)
            ListenButtons(size: 72) { model.speaker.say(word, slow: $0) }
            if !hook.isEmpty {
                Label(hook, systemImage: "lightbulb.fill").font(.callout).card()
            }
            if let s = word.s.first { SentenceRow(word: word, sentence: s).card() }
            Button("Continue", action: next).buttonStyle(MainButton()).accessibilityIdentifier("continue")
        }
        .onAppear { if model.settings.autoplay { model.speaker.say(word) } }
    }
}

/// A sentence with the taught word highlighted; tap to hear it.
struct SentenceRow: View {
    @Environment(AppModel.self) private var model
    let word: Word
    let sentence: Sentence

    var body: some View {
        Button { model.speaker.say(sentence, of: word) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(Theme.blue).padding(.top, 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(highlighted).font(.system(.body, design: .rounded))
                    Text(sentence.en).font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(sentence.fr) \(sentence.en)")
        .accessibilityHint("Plays the sentence")
    }

    private var highlighted: AttributedString {
        // Split around the blank so that the right occurrence is marked when a word appears twice.
        let parts = sentence.blanked.components(separatedBy: "_____")
        guard parts.count == 2 else { return AttributedString(sentence.fr) }
        var target = AttributedString(sentence.target)
        target.foregroundColor = Theme.blue
        target.font = .system(.body, design: .rounded).bold()
        return AttributedString(parts[0]) + target + AttributedString(parts[1])
    }
}

// MARK: Four choices

struct ChoiceView: View {
    enum Style { case meaning, picture, french }
    @Environment(AppModel.self) private var model
    let title: String
    let word: Word
    let options: [Word]
    let style: Style
    let answer: (Bool) -> Void
    @State private var chosen: Word?

    var body: some View {
        VStack(spacing: 22) {
            QuestionTitle(text: title)
            if style == .french {
                VStack(spacing: 8) {
                    WordPicture(word: word, size: 120)
                    Text(word.en).font(.system(.title2, design: .rounded).weight(.semibold)).multilineTextAlignment(.center)
                }
            } else {
                ListenButtons { model.speaker.say(word, slow: $0) }
            }
            if style == .picture {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(options) { option in
                        button(option) {
                            VStack(spacing: 8) {
                                if let image = model.pictures.stock(option) {
                                    Image(uiImage: image).resizable().scaledToFit().frame(height: 84).accessibilityHidden(true)
                                }
                                Text(option.shortMeaning).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, minHeight: 130)
                        }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    ForEach(options) { option in
                        button(option) {
                            Text(style == .french ? option.display : option.shortMeaning)
                                .font(.system(.title3, design: .rounded).weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                    }
                }
            }
        }
        .onAppear { if style != .french { model.speaker.say(word) } }
    }

    private func button(_ option: Word, @ViewBuilder label: () -> some View) -> some View {
        Button {
            guard chosen == nil else { return }
            chosen = option
            answer(option == word)
        } label: {
            label()
                .multilineTextAlignment(.center)
                .padding(12)
                .modifier(OptionLook(state: state(option)))
        }
        .buttonStyle(.plain)
        .answerMark(option == word)
    }

    private func state(_ option: Word) -> OptionLook.Look {
        guard let chosen else { return .plain }
        if option == word { return .right }
        return option == chosen ? .wrong : .plain
    }
}

struct OptionLook: ViewModifier {
    enum Look { case plain, selected, right, wrong }
    let state: Look
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(color, lineWidth: state == .plain ? 1.5 : 3))
            .overlay(alignment: .topTrailing) {
                // A symbol as well as a color, for learners who cannot tell red from green.
                if state == .right || state == .wrong {
                    Image(systemName: state == .right ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(color).padding(8)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18))
    }
    private var color: Color {
        switch state {
        case .plain: return Theme.line
        case .selected: return Theme.blue
        case .right: return Theme.green
        case .wrong: return Theme.red
        }
    }
}

// MARK: Missing word

struct BlankView: View {
    let word: Word
    let sentence: Sentence
    let options: [String]
    let answer: (Bool) -> Void
    @State private var chosen: String?

    var body: some View {
        VStack(spacing: 22) {
            QuestionTitle(text: "Complete the sentence")
            VStack(alignment: .leading, spacing: 8) {
                Text(chosen == nil ? sentence.blanked : sentence.fr).font(.system(.title2, design: .rounded).weight(.semibold))
                    .accessibilityLabel(sentence.blanked.replacingOccurrences(of: "_____", with: "blank"))
                Text(sentence.en).foregroundStyle(.secondary)
            }
            .card()
            VStack(spacing: 12) {
                ForEach(options, id: \.self) { option in
                    Button {
                        guard chosen == nil else { return }
                        chosen = option
                        answer(option == sentence.target)
                    } label: {
                        Text(option).font(.system(.title3, design: .rounded).weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .padding(12)
                            .modifier(OptionLook(state: state(option)))
                    }
                    .buttonStyle(.plain)
                    .answerMark(option == sentence.target)
                }
            }
        }
    }

    private func state(_ option: String) -> OptionLook.Look {
        guard let chosen else { return .plain }
        if option == sentence.target { return .right }
        return option == chosen ? .wrong : .plain
    }
}

// MARK: Build a sentence

struct BuildView: View {
    let sentence: Sentence
    let tiles: [String]
    let answer: (Bool) -> Void
    /// Indices into `tiles`, in the order chosen.
    @State private var picked: [Int] = []
    @State private var checked = false

    var body: some View {
        VStack(spacing: 22) {
            QuestionTitle(text: "Say this in French")
            Text(sentence.en).font(.system(.title3, design: .rounded).weight(.semibold)).card()
            FlowLayout {
                ForEach(picked, id: \.self) { i in
                    tile(i) { picked.removeAll { $0 == i } }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 2, dash: [6])))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Your sentence")
            FlowLayout {
                ForEach(tiles.indices, id: \.self) { i in
                    let used = picked.contains(i)
                    tile(i) { picked.append(i) }
                        .opacity(used ? 0 : 1)
                        .disabled(used)
                        .accessibilityHidden(used)
                        .answerMark(i == nextRight)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Check") {
                checked = true
                answer(picked.map { tiles[$0] } == sentence.tiles)
            }
            .buttonStyle(MainButton())
            .disabled(picked.isEmpty || checked)
            .accessibilityIdentifier("check")
        }
        .animation(.snappy(duration: 0.2), value: picked)
    }

    /// The tile a perfect learner would tap next.
    private var nextRight: Int? {
        let goal = sentence.tiles
        guard picked.count < goal.count else { return nil }
        return tiles.indices.first { !picked.contains($0) && tiles[$0] == goal[picked.count] }
    }

    private func tile(_ i: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(tiles[i]).font(.system(.title3, design: .rounded).weight(.medium))
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

/// Lays views out like words in a paragraph.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(width, subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, arrange(bounds.width, subviews).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .init(width: bounds.width, height: nil))
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0 && x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, widest, y + row)
    }
}

// MARK: Pairs

struct MatchView: View {
    @Environment(AppModel.self) private var model
    let words: [Word]
    let answer: (Bool) -> Void
    @State private var right: [Word]
    @State private var french: Word?
    @State private var english: Word?
    @State private var matched: Set<Int> = []
    @State private var wrong: Set<String> = []
    @State private var misses = 0

    init(words: [Word], answer: @escaping (Bool) -> Void) {
        self.words = words
        self.answer = answer
        _right = State(initialValue: words.shuffled())
    }

    var body: some View {
        VStack(spacing: 22) {
            QuestionTitle(text: "Match the pairs")
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 12) {
                    ForEach(words) { w in
                        cell(w.display, key: "f\(w.id)", selected: french == w, done: matched.contains(w.id)) {
                            french = w
                            model.speaker.say(w)
                            check()
                        }
                        .answerMark(french == nil && w == words.first { !matched.contains($0.id) })
                    }
                }
                VStack(spacing: 12) {
                    ForEach(right) { w in
                        cell(w.shortMeaning, key: "e\(w.id)", selected: english == w, done: matched.contains(w.id)) {
                            english = w
                            check()
                        }
                        .answerMark(french == w)
                    }
                }
            }
        }
    }

    private func check() {
        guard let f = french, let e = english else { return }
        french = nil
        english = nil
        if f == e {
            matched.insert(f.id)
            if matched.count == words.count { answer(misses <= 1) }
        } else {
            misses += 1
            let pair: Set = ["f\(f.id)", "e\(e.id)"]
            wrong = pair
            Task {
                try? await Task.sleep(for: .seconds(0.6))
                if wrong == pair { wrong = [] }
            }
        }
    }

    private func cell(_ text: String, key: String, selected: Bool, done: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(.body, design: .rounded).weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(3).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 56)
                .padding(6)
                .modifier(OptionLook(state: done ? .right : wrong.contains(key) ? .wrong : selected ? .selected : .plain))
        }
        .buttonStyle(.plain)
        .disabled(done)
        .opacity(done ? 0.45 : 1)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Speak

struct SpeakView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let word: Word
    let sentence: Sentence?
    let answer: (Bool) -> Void
    let skip: () -> Void
    @State private var tries = 0
    @State private var tiles: [Bool] = []
    @State private var missed = false

    var body: some View {
        let listening = model.listener.state == .listening
        VStack(spacing: 22) {
            QuestionTitle(text: sentence == nil ? "Say this word" : "Say this sentence")
            VStack(spacing: 10) {
                if let sentence {
                    FlowLayout(spacing: 6) {
                        ForEach(Array(sentence.tiles.enumerated()), id: \.offset) { i, tile in
                            Text(tile).font(.system(.title2, design: .rounded).weight(.semibold))
                                .foregroundStyle(tiles.indices.contains(i) && tiles[i] ? Theme.green : .primary)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(sentence.fr)
                    Text(sentence.en).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(word.display).font(.system(size: 40, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity)
                    SoundLine(word: word)
                    Text(word.en).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .card()
            ListenButtons(size: 60) { play(slow: $0) }.disabled(listening)

            Button {
                if listening { model.listener.stop() } else { listen() }
            } label: {
                Label(listening ? "Listening… tap when done" : tries == 0 ? "Tap and speak" : "Try again",
                      systemImage: listening ? "waveform" : "mic.fill")
            }
            .buttonStyle(MainButton(color: listening ? Color(red: 0.76, green: 0.23, blue: 0.16) : Theme.fill))

            status

            Button(tries >= 2 ? "Move on" : "I can’t speak now") {
                model.listener.cancel()
                if tries >= 2 { answer(false) } else { skip() }
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("skip-speaking")
        }
        .onAppear { if model.settings.autoplay { play(slow: false) } }
    }

    @ViewBuilder private var status: some View {
        switch model.listener.state {
        case .denied:
            VStack(spacing: 8) {
                Text("To check your pronunciation, allow the microphone and speech recognition in Settings.")
                    .multilineTextAlignment(.center)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .frame(minHeight: 44)
            }
        case .failed(let message):
            Text(message).multilineTextAlignment(.center).foregroundStyle(.secondary)
        case .listening:
            Text(model.listener.heard.first ?? " ").foregroundStyle(.secondary)
        case .idle:
            if missed {
                Text(model.listener.heard.first.map { "I heard “\($0)”. Listen once more, then try again." }
                     ?? "I didn’t hear anything. Speak close to your iPhone.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
        }
    }

    private func play(slow: Bool) {
        if let sentence { model.speaker.say(sentence, of: word, slow: slow) } else { model.speaker.say(word, slow: slow) }
    }

    private func listen() {
        model.speaker.stop()
        missed = false
        let list = model.list, word = word, sentence = sentence
        func good(_ heard: [String]) -> Bool {
            if let sentence {
                return SpeechCheck.heardTiles(sentence: sentence, heard: heard, list: list).allSatisfy { $0 }
            }
            return SpeechCheck.matches(word: word, heard: heard, list: list)
        }
        model.listener.start(expecting: [sentence?.fr ?? word.display], limit: sentence == nil ? 4 : 8, matched: good) { heard in
            tries += 1
            if let sentence { tiles = SpeechCheck.heardTiles(sentence: sentence, heard: heard, list: list) }
            if sentence == nil ? good(heard) : SpeechCheck.passes(tiles) {
                answer(true)
            } else {
                missed = true
            }
        }
    }
}

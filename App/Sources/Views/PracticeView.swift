import FrenchCore
import SwiftUI

struct PracticeView: View {
    @Environment(AppModel.self) private var model
    @State private var session: SessionKind?

    var body: some View {
        let due = model.progress.dueIDs(now: Date()).count
        let tricky = model.progress.trickyIDs(limit: 15).count
        let learned = model.progress.learnedCount
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(due == 0 ? "You’re all caught up" : due == 1 ? "1 word to review" : "\(due) words to review")
                            .font(.system(.title, design: .rounded).bold())
                        Text(learned == 0 ? "Finish your first lesson and its words will come back here just before you’d forget them."
                             : due == 0 ? "Words come back here just before you’d forget them."
                             : "Reviewing now is what moves these into long-term memory.")
                            .foregroundStyle(.secondary)
                        Button("Review") { session = .review }.buttonStyle(MainButton()).disabled(due == 0)
                    }
                    .card()
                    row("Listening", "Train your ear on words you know", "ear.fill", enabled: learned > 0) { session = .listening }
                    if model.canSpeak {
                        row("Speaking", "Say words and sentences aloud", "mic.fill", enabled: learned > 0) { session = .speaking }
                    }
                    row("Tricky words", tricky == 0 ? "Words you miss will collect here" : "The \(tricky) you miss most", "exclamationmark.bubble.fill",
                        enabled: tricky > 0) { session = .tricky }
                    NavigationLink { SoundsGuideView() } label: {
                        rowLabel("French sounds", "The sounds English doesn’t have", "waveform")
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .readable()
            }
            .background(Theme.page.ignoresSafeArea())
            .navigationTitle("Practice")
        }
        .fullScreenCover(item: $session) { SessionView(session: model.makeSession($0)) }
    }

    private func row(_ title: String, _ detail: String, _ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, detail, icon) }.buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.55)
    }

    private func rowLabel(_ title: String, _ detail: String, _ icon: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.title2).foregroundStyle(Theme.blue).frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.headline, design: .rounded))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .card()
        .contentShape(Rectangle())
    }
}

/// A short tour of the sounds that need practice, each with words to hear.
struct SoundsGuideView: View {
    @Environment(AppModel.self) private var model

    private struct Sound { let say, ipa, how: String; let words: [String] }
    private let sounds = [
        Sound(say: "ew", ipa: "y", how: "Say “ee”, hold your tongue still and round your lips.", words: ["tu", "rue", "sûr", "lune"]),
        Sound(say: "oo", ipa: "u", how: "Like “food”, with tighter lips.", words: ["vous", "jour", "rouge", "bouche"]),
        Sound(say: "eu", ipa: "ø / œ", how: "Say “ay” and round your lips. More open before an r.", words: ["deux", "feu", "peur", "cœur"]),
        Sound(say: "uh", ipa: "ə", how: "The quick “a” in “about”. Often dropped in fast speech.", words: ["le", "que", "petit", "demain"]),
        Sound(say: "ay", ipa: "e", how: "“Say” without the glide at the end.", words: ["été", "parler", "clé", "bébé"]),
        Sound(say: "eh", ipa: "ɛ", how: "The “e” in “bed”.", words: ["mère", "tête", "après", "neige"]),
        Sound(say: "ahⁿ", ipa: "ɑ̃", how: "“Ah” through your nose. Don’t pronounce the n.", words: ["temps", "enfant", "blanc", "chanter"]),
        Sound(say: "ohⁿ", ipa: "ɔ̃", how: "“Oh” through your nose, lips rounded.", words: ["bon", "maison", "nom", "poisson"]),
        Sound(say: "aⁿ", ipa: "ɛ̃", how: "The “a” in “sang” through your nose, stopping before the n.", words: ["pain", "vin", "chien", "demain"]),
        Sound(say: "r", ipa: "ʁ", how: "A soft rasp at the back of the throat, close to a gentle gargle.", words: ["rouge", "merci", "frère", "partir"]),
        Sound(say: "zh", ipa: "ʒ", how: "The “s” in “measure”.", words: ["je", "jour", "manger", "jaune"]),
        Sound(say: "sh", ipa: "ʃ", how: "French “ch” is always “sh”.", words: ["chat", "chaud", "chercher", "bouche"]),
        Sound(say: "ny", ipa: "ɲ", how: "The “ny” in “canyon”.", words: ["ligne", "montagne", "gagner", "signe"]),
        Sound(say: "wah", ipa: "wa", how: "The spelling “oi” sounds like “wah”.", words: ["moi", "voir", "trois", "soir"]),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("The blue spelling under each word is a guide for English speakers. CAPITALS show the stressed syllable, and a raised ⁿ means the vowel goes through your nose. Final consonants are usually silent.")
                    .foregroundStyle(.secondary)
                ForEach(sounds, id: \.say) { sound in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(sound.say).font(.system(.title, design: .rounded).bold()).foregroundStyle(Theme.blue)
                            Text("/\(sound.ipa)/").foregroundStyle(.secondary)
                        }
                        Text(sound.how)
                        FlowLayout {
                            ForEach(sound.words, id: \.self) { text in
                                if let word = model.list.words.first(where: { $0.fr == text }) {
                                    Button { model.speaker.say(word) } label: {
                                        Label(text, systemImage: "speaker.wave.2.fill").font(.system(.body, design: .rounded).weight(.semibold))
                                            .padding(.horizontal, 14).frame(minHeight: 44)
                                            .background(Theme.page, in: Capsule())
                                    }
                                }
                            }
                        }
                    }
                    .card()
                }
            }
            .padding(16)
            .readable()
        }
        .background(Theme.page.ignoresSafeArea())
        .navigationTitle("French sounds")
        .navigationBarTitleDisplayMode(.inline)
    }
}

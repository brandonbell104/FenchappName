import FrenchCore
import SwiftUI

/// Turns the learner's idea into a picture. Nothing is sent until they have agreed to it once.
struct PictureSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let word: Word
    @State var idea: String
    @State private var result: UIImage?
    @State private var problem: String?
    @State private var task: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView {
                Group { if model.settings.pictureConsent { maker } else { consent } }
                    .padding(20)
                    .readable()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.page.ignoresSafeArea())
            .navigationTitle(word.display)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .onDisappear { task?.cancel() }
    }

    private var consent: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Pictures are made by OpenAI").font(.system(.title, design: .rounded).bold())
            Text("To draw your picture, Deux Mille sends these to OpenAI, the company behind ChatGPT:")
            VStack(alignment: .leading, spacing: 10) {
                Label("The French word and its meaning", systemImage: "character.book.closed")
                Label("The idea you type", systemImage: "text.bubble")
            }
            .card()
            if OwnKey.value == nil {
                Text("They go through our server with a random install number and a device check from Apple, used only to limit pictures per day.")
            }
            Text("Please don’t include personal details in your idea. Your name, photos, voice and progress are never sent.")
            Link("Read the privacy policy", destination: Links.privacy)
            Button("Agree and continue") { model.settings.pictureConsent = true }.buttonStyle(MainButton())
            Button("Not now") { dismiss() }.buttonStyle(QuietButton())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var maker: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 24).fill(Theme.card)
                if let result {
                    Image(uiImage: result).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 24))
                        .accessibilityLabel("Picture for \(word.fr)")
                } else if task != nil {
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.large)
                        Text("Drawing… this can take up to a minute").foregroundStyle(.secondary)
                    }
                } else {
                    WordPicture(word: word, size: 180)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 8) {
                Text("What should it show?").font(.system(.headline, design: .rounded))
                TextField("A bread van parked in a pantry", text: $idea, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
                    .onChange(of: idea) { _, new in if new.count > PictureMaker.ideaLimit { idea = String(new.prefix(PictureMaker.ideaLimit)) } }
                Text("Leave it empty to picture the meaning.").font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let problem { Text(problem).foregroundStyle(Theme.red).multilineTextAlignment(.center) }
            if let image = result {
                Button("Use this picture") {
                    do {
                        try model.pictures.save(image, for: word, ai: true)
                        dismiss()
                    } catch {
                        problem = "The picture couldn’t be saved. Your iPhone may be out of storage."
                    }
                }
                .buttonStyle(MainButton())
                Button("Try another", action: make).buttonStyle(QuietButton())
            } else {
                Button("Make the picture", action: make).buttonStyle(MainButton()).disabled(task != nil)
            }
            Text("AI pictures can be wrong or odd. You can report one from the word’s page.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private func make() {
        guard task == nil else { return }
        problem = nil
        result = nil
        task = Task {
            do {
                result = try await PictureMaker.make(word: word, idea: idea, installID: model.settings.installID)
            } catch is CancellationError {
            } catch {
                problem = error.localizedDescription
            }
            task = nil
        }
    }
}

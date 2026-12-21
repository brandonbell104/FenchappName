import FrenchCore
import PhotosUI
import SwiftUI

struct WordsView: View {
    enum Filter: String, CaseIterable { case all = "All", learned = "Learned", starred = "Starred" }
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var filter = Filter.all

    private var shown: [Word] {
        let q = SpeechCheck.fold(search.trimmingCharacters(in: .whitespaces))
        return model.list.words.filter { w in
            switch filter {
            case .all: break
            case .learned: if model.progress.words[w.id] == nil { return false }
            case .starred: if !model.progress.starred.contains(w.id) { return false }
            }
            return q.isEmpty || SpeechCheck.fold(w.fr).contains(q) || SpeechCheck.fold(w.en).contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            let words = shown
            List {
                Picker("Show", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                ForEach(words) { word in
                    NavigationLink(value: word) { WordRow(word: word) }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.page.ignoresSafeArea())
            .overlay {
                if words.isEmpty {
                    if search.isEmpty {
                        ContentUnavailableView(filter == .starred ? "No starred words" : "No words learned yet",
                                               systemImage: filter == .starred ? "star" : "character.book.closed",
                                               description: Text(filter == .starred ? "Tap the star on any word to keep it here."
                                                                 : "Finish a lesson and its words will appear here."))
                    } else {
                        ContentUnavailableView.search(text: search)
                    }
                }
            }
            .navigationTitle("Words")
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "French or English")
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
        }
    }
}

private struct WordRow: View {
    @Environment(AppModel.self) private var model
    let word: Word
    var body: some View {
        HStack(spacing: 12) {
            Text("\(word.id)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(word.display).font(.system(.headline, design: .rounded))
                Text(word.en).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let state = model.progress.words[word.id] {
                Image(systemName: state.isMastered ? "crown.fill" : "checkmark.circle.fill")
                    .foregroundStyle(state.isMastered ? Theme.gold : Theme.green)
                    .accessibilityLabel(state.isMastered ? "Mastered" : "Learned")
            }
        }
    }
}

struct WordDetailView: View {
    @Environment(AppModel.self) private var model
    let word: Word
    @State private var hook = ""
    @State private var photo: PhotosPickerItem?
    @State private var making = false
    @State private var problem: String?
    @FocusState private var editing: Bool

    var body: some View {
        let custom = model.pictures.custom[word.id]
        ScrollView {
            VStack(spacing: 18) {
                WordPicture(word: word, size: custom == nil ? 150 : 240)
                VStack(spacing: 6) {
                    Text(word.display).font(.system(size: 40, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
                    SoundLine(word: word)
                    Text(word.en).font(.title3).multilineTextAlignment(.center)
                    Text(["No. \(word.id)", word.pos, word.genderLabel].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ListenButtons(size: 72) { model.speaker.say(word, slow: $0) }
                memory(custom)
                VStack(alignment: .leading, spacing: 16) {
                    Text("In sentences").font(.system(.title3, design: .rounded).bold())
                    ForEach(word.s, id: \.self) { s in
                        VStack(alignment: .leading, spacing: 4) {
                            SentenceRow(word: word, sentence: s)
                            if let id = s.id {
                                Text("Tatoeba #\(String(id)) by \(s.by ?? "a contributor")").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .card()
            }
            .padding(16)
            .readable()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.page.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                let starred = model.progress.starred.contains(word.id)
                Button { model.toggleStar(word) } label: { Image(systemName: starred ? "star.fill" : "star") }
                    .accessibilityLabel(starred ? "Remove star" : "Star this word")
            }
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } }
        }
        .onAppear { hook = model.hook(for: word) }
        .onDisappear { model.setHook(hook, for: word); model.speaker.stop() }
        .onChange(of: editing) { _, now in if !now { model.setHook(hook, for: word) } }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
                    try model.pictures.save(image, for: word, ai: false)
                } catch {
                    problem = "That photo couldn’t be added. Try a different one."
                }
            }
        }
        .sheet(isPresented: $making) { PictureSheet(word: word, idea: hook) }
        .alert("Photo not added", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } }), presenting: problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0) }
    }

    private func memory(_ custom: Bool?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Memory hook").font(.system(.title3, design: .rounded).bold())
            Text("Link the sound of the word to a picture in your mind. The sillier it is, the better it sticks.")
                .font(.subheadline).foregroundStyle(.secondary)
            TextField("What does “\(word.fr)” sound like?", text: $hook, axis: .vertical)
                .lineLimit(2...5)
                .focused($editing)
                .padding(12)
                .background(Theme.page, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
            if PictureMaker.isReady {
                Button { editing = false; making = true } label: { Label("Make a picture", systemImage: "sparkles") }
                    .buttonStyle(QuietButton())
            }
            PhotosPicker(selection: $photo, matching: .images) { Label("Use my own photo", systemImage: "photo") }
                .buttonStyle(QuietButton())
            if let custom {
                Button(role: .destructive) { model.pictures.remove(for: word) } label: { Label("Remove my picture", systemImage: "trash") }
                    .frame(maxWidth: .infinity, minHeight: 44)
                if custom {
                    HStack {
                        Text("Made with AI").foregroundStyle(.secondary)
                        Spacer()
                        Link("Report this picture", destination: Links.site)
                    }
                    .font(.caption)
                }
            }
        }
        .card()
    }
}

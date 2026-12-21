import AVFoundation
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var hasKey = OwnKey.value != nil
    @State private var keyProblem = false
    @State private var erasing = false
    @State private var remindersDenied = false
    @State private var voices: [AVSpeechSynthesisVoice] = []

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Learning") {
                Picker("Daily goal", selection: $model.settings.dailyGoal) {
                    ForEach(DailyGoal.all, id: \.xp) { Text("\($0.name), \($0.xp) points").tag($0.xp) }
                }
                Toggle("Speaking exercises", isOn: $model.settings.speakingExercises)
            }
            Section {
                Toggle("Play audio automatically", isOn: $model.settings.autoplay)
                Toggle("Always speak slowly", isOn: $model.settings.slowVoice)
                Picker("Voice", selection: $model.settings.voiceID) {
                    Text("Deux Mille").tag(String?.none)
                    ForEach(voices, id: \.identifier) { Text($0.name).tag(String?.some($0.identifier)) }
                }
                Button("Hear the voice") { if let hello = model.list.words.first(where: { $0.fr == "bonjour" }) { model.speaker.say(hello) } }
            } header: { Text("Sound") } footer: {
                Text("You can also use a French voice from your iPhone. To add better ones, open iPhone Settings, search for Spoken Content, tap Voices, then French, and download an Enhanced or Premium voice.")
            }
            Section("Reminder") {
                Toggle("Daily reminder", isOn: Binding(get: { model.settings.reminderOn }, set: setReminder))
                if model.settings.reminderOn {
                    DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                }
            }
            Section {
                if hasKey {
                    Label("Your OpenAI key is saved on this iPhone", systemImage: "checkmark.shield.fill")
                    Button("Remove key", role: .destructive) { OwnKey.set(nil); hasKey = false }
                } else {
                    SecureField("Your own OpenAI API key (optional)", text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Save key") {
                        hasKey = OwnKey.set(key)
                        keyProblem = !hasKey
                        if hasKey { key = "" }
                    }
                    .disabled(key.trimmingCharacters(in: .whitespaces).count < 20)
                }
                if model.settings.pictureConsent {
                    Button("Stop sending ideas to OpenAI") { model.settings.pictureConsent = false }
                }
            } header: { Text("AI memory pictures") } footer: {
                Text(PictureMaker.serverURL == nil
                     ? "With an OpenAI API key you can turn any memory hook into a picture from a word’s page. OpenAI bills your account for each one."
                     : "You can make a few pictures a day for free from any word’s page. With your own OpenAI API key there is no daily limit, and OpenAI bills your account.")
            }
            Section("About") {
                NavigationLink("Where the words come from") { CreditsView() }
                NavigationLink("Privacy") { PrivacyView() }
                Link("Help and feedback", destination: Links.site)
                LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
            }
            Section {
                Button("Erase all progress", role: .destructive) { erasing = true }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.page.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { voices = Speaker.frenchVoices }
        .confirmationDialog("Erase all progress?", isPresented: $erasing, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { model.eraseEverything() }
        } message: { Text("Your learned words, streak, memory hooks and pictures will be deleted from this iPhone. This can’t be undone.") }
        .alert("Notifications are off", isPresented: $remindersDenied) {
            Button("OK", role: .cancel) {}
        } message: { Text("Allow notifications for Deux Mille in your iPhone’s Settings, then try again.") }
        .alert("The key couldn’t be saved", isPresented: $keyProblem) { Button("OK", role: .cancel) {} }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(from: DateComponents(hour: model.settings.reminderHour, minute: model.settings.reminderMinute)) ?? Date()
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            model.settings.reminderHour = c.hour ?? 19
            model.settings.reminderMinute = c.minute ?? 0
            setReminder(true)
        }
    }

    private func setReminder(_ on: Bool) {
        model.settings.reminderOn = on
        guard on else { return Reminders.cancel() }
        Task {
            if await !Reminders.schedule(hour: model.settings.reminderHour, minute: model.settings.reminderMinute) {
                model.settings.reminderOn = false
                remindersDenied = true
            }
        }
    }
}

struct CreditsView: View {
    var body: some View {
        List {
            Section("The 2,000 words") {
                Text("The ranking comes from Lexique 3.83, a database built by psychologists at French universities. It counts how often each word is spoken in 50 million words of film and television subtitles, which research has found to match everyday speech better than books do.")
                Text("All forms of a word are counted together, so “suis”, “es” and “sont” all count toward “être”. Swear words, sexual words and stray subtitle noise were left out, and the next most common words took their places.")
                Text("New, B., Brysbaert, M., Veronis, J., & Pallier, C. (2007). The use of film subtitles to estimate word frequencies. Applied Psycholinguistics, 28(4), 661–677.").font(.footnote)
                Link("Lexique, CC BY-SA 4.0", destination: URL(string: "http://www.lexique.org")!)
            }
            Section("Sentences") {
                Text("Most example sentences were written and translated by volunteers at Tatoeba. Each one shows its number and author on the word’s page.")
                Link("Tatoeba, CC BY 2.0 FR", destination: URL(string: "https://tatoeba.org")!)
            }
            Section("Pictures") {
                Text("Built-in pictures are Fluent Emoji, © Microsoft Corporation, used under the MIT License.")
                Link("Fluent Emoji", destination: URL(string: "https://github.com/microsoft/fluentui-emoji")!)
            }
            Section("Voice") {
                Text("The French voice is computer-generated with Supertonic 3 by Supertone Inc., and each recording was checked with speech recognition.")
                Link("Supertonic", destination: URL(string: "https://github.com/supertone-inc/supertonic")!)
            }
            Section("Memory hooks") {
                Text("Linking a word’s sound to a vivid picture is called the keyword method. Atkinson and Raugh tested it in the 1970s and found that learners remembered far more foreign words with it.")
                Text("Atkinson, R. C. (1975). Mnemotechnics in second-language learning. American Psychologist, 30(8), 821–828.").font(.footnote)
            }
            Section("Sharing this word list") {
                Text("The word list in this app adapts Lexique and is available under the same CC BY-SA 4.0 license from the project page.")
                Link("Project page", destination: URL(string: "https://github.com/brandonbell104/FenchappName")!)
            }
            Section("MIT License for Fluent Emoji") { Text(Self.mit).font(.caption) }
        }
        .navigationTitle("Credits")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static let mit = """
    Copyright (c) Microsoft Corporation.

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

struct PrivacyView: View {
    var body: some View {
        List {
            Section("The short version") {
                Text("There are no accounts, no ads and no tracking. Your progress, memory hooks and photos stay on your iPhone and in your own device backups.")
            }
            Section("Speaking exercises") {
                Text("Your speech goes to Apple’s speech recognition to check your pronunciation. It is processed on your iPhone when your iPhone supports that for French; otherwise Apple processes it on its servers. Deux Mille never stores or receives recordings.")
            }
            Section("AI memory pictures") {
                Text("Only if you agree, the French word, its meaning and the idea you type are sent to OpenAI to make a picture. When you use the app’s free pictures, they pass through our server with a random install number and a device check from Apple, used only to limit pictures per day. If you add your own OpenAI key, it is kept in this iPhone’s Keychain and requests go straight to OpenAI.")
            }
            Section { Link("Full privacy policy", destination: Links.privacy) }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

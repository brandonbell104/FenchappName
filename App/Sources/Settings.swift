import Foundation

/// Preferences, saved with the progress file.
struct Settings: Codable, Equatable {
    var onboarded = false
    var dailyGoal = 20
    var speakingExercises = true
    var autoplay = true
    var slowVoice = false
    var voiceID: String?
    var reminderOn = false
    var reminderHour = 19
    var reminderMinute = 0
    /// True once the learner has agreed to send picture ideas to OpenAI.
    var pictureConsent = false
    /// Random ID used only to count pictures per day. Not linked to a person.
    var installID = UUID().uuidString

    init() {}

    // Missing keys fall back to defaults, so adding a setting never loses the saved file.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? d.onboarded
        dailyGoal = try c.decodeIfPresent(Int.self, forKey: .dailyGoal) ?? d.dailyGoal
        speakingExercises = try c.decodeIfPresent(Bool.self, forKey: .speakingExercises) ?? d.speakingExercises
        autoplay = try c.decodeIfPresent(Bool.self, forKey: .autoplay) ?? d.autoplay
        slowVoice = try c.decodeIfPresent(Bool.self, forKey: .slowVoice) ?? d.slowVoice
        voiceID = try c.decodeIfPresent(String.self, forKey: .voiceID)
        reminderOn = try c.decodeIfPresent(Bool.self, forKey: .reminderOn) ?? d.reminderOn
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? d.reminderHour
        reminderMinute = try c.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? d.reminderMinute
        pictureConsent = try c.decodeIfPresent(Bool.self, forKey: .pictureConsent) ?? d.pictureConsent
        installID = try c.decodeIfPresent(String.self, forKey: .installID) ?? d.installID
    }
}

enum Links {
    static let site = URL(string: "https://brandonbell104.github.io/FenchappName/")!
    static let privacy = URL(string: "https://brandonbell104.github.io/FenchappName/privacy.html")!
}

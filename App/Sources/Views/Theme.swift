import FrenchCore
import SwiftUI

enum Theme {
    static let blue = dynamic(0x2450B2, 0x8FB0FF)
    /// Filled buttons keep the same blue in dark mode so that white text stays readable.
    static let fill = dynamic(0x2450B2, 0x3D6BDB)
    static let red = dynamic(0xC23B2A, 0xFF8F7E)
    static let gold = dynamic(0xE09B12, 0xF7C14B)
    static let green = dynamic(0x1D7A4C, 0x63D297)
    static let page = dynamic(0xFBF8F2, 0x12151C)
    static let card = dynamic(0xFFFFFF, 0x1D222D)
    static let line = dynamic(0xE4DED2, 0x343B4A)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        func make(_ v: UInt32) -> UIColor {
            UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? make(dark) : make(light) })
    }
}

struct MainButton: ButtonStyle {
    var color = Theme.fill
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded))
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(enabled ? Color.white : Color.secondary)
            .background(enabled ? color : Theme.line, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Theme.blue)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.line))
    }
}

extension View {
    func card() -> some View { modifier(Card()) }
    /// Keeps phone-width layouts readable when the app runs on a large screen.
    func readable() -> some View { frame(maxWidth: 560).frame(maxWidth: .infinity) }
}

/// Large play button, with a slower one beside it.
struct ListenButtons: View {
    var size: CGFloat = 84
    let play: (_ slow: Bool) -> Void
    var body: some View {
        HStack(spacing: 16) {
            Button { play(false) } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: size * 0.38, weight: .bold))
                    .frame(width: size, height: size)
                    .foregroundStyle(.white)
                    .background(Theme.fill, in: Circle())
            }
            .accessibilityLabel("Play")
            Button { play(true) } label: {
                Image(systemName: "tortoise.fill")
                    .font(.system(size: size * 0.24, weight: .bold))
                    .frame(width: max(48, size * 0.6), height: max(48, size * 0.6))
                    .foregroundStyle(Theme.blue)
                    .background(Theme.card, in: Circle())
                    .overlay(Circle().stroke(Theme.line, lineWidth: 1.5))
            }
            .accessibilityLabel("Play slowly")
        }
        .buttonStyle(.plain)
    }
}

struct WordPicture: View {
    @Environment(AppModel.self) private var model
    let word: Word
    var size: CGFloat = 140
    var body: some View {
        if let image = model.pictures.image(for: word) {
            let custom = model.pictures.custom[word.id] != nil
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: custom ? size * 0.14 : 0))
                .accessibilityHidden(true)
        }
    }
}

/// How a word sounds: respelling first, IPA for those who read it.
struct SoundLine: View {
    let word: Word
    var body: some View {
        VStack(spacing: 2) {
            Text(word.say).font(.system(.title3, design: .rounded).weight(.semibold)).foregroundStyle(Theme.blue)
            Text("/\(word.ipa)/").font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sounds like \(word.say)")
    }
}

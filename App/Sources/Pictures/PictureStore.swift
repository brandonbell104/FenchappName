import FrenchCore
import Observation
import UIKit

/// The learner's own pictures, one per word, kept on the device. They replace the built-in ones.
@MainActor @Observable
final class PictureStore {
    @ObservationIgnored private let folder: URL
    /// Word IDs with a picture; `true` when it was made by AI.
    private(set) var custom: [Int: Bool] = [:]
    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            let parts = name.split(separator: ".")
            guard parts.count == 3, parts[2] == "jpg", let id = Int(parts[0]) else { continue }
            custom[id] = parts[1] == "ai"
        }
    }

    private func url(_ id: Int, ai: Bool) -> URL { folder.appending(path: "\(id).\(ai ? "ai" : "photo").jpg") }

    func image(for word: Word) -> UIImage? {
        if let ai = custom[word.id] {
            return load(url(word.id, ai: ai), key: "c\(word.id)")
        }
        return stock(word)
    }

    func stock(_ word: Word) -> UIImage? {
        guard !word.pic.isEmpty, let url = Bundle.main.url(forResource: word.pic, withExtension: "webp", subdirectory: "Pictures") else { return nil }
        return load(url, key: word.pic)
    }

    private func load(_ url: URL, key: String) -> UIImage? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    /// Saves a square, reduced copy.
    func save(_ image: UIImage, for word: Word, ai: Bool) throws {
        let side: CGFloat = 768
        let scale = side / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let square = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).jpegData(withCompressionQuality: 0.85) { _ in
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        remove(for: word)
        try square.write(to: url(word.id, ai: ai), options: .atomic)
        custom[word.id] = ai
    }

    func remove(for word: Word) {
        guard let ai = custom[word.id] else { return }
        try? FileManager.default.removeItem(at: url(word.id, ai: ai))
        custom[word.id] = nil
        cache.removeObject(forKey: "c\(word.id)" as NSString)
    }

    func removeAll() {
        for (id, ai) in custom { try? FileManager.default.removeItem(at: url(id, ai: ai)) }
        custom = [:]
        cache.removeAllObjects()
    }
}

import DeviceCheck
import FrenchCore
import Security
import UIKit

/// Makes memory pictures with OpenAI, either through the app's own server (which holds the key)
/// or with a key the learner has entered.
enum PictureMaker {
    enum Failure: LocalizedError {
        case notSetUp, refused, limit(String), badKey, offline, server
        var errorDescription: String? {
            switch self {
            case .notSetUp: return "Picture making isn’t set up."
            case .refused: return "That idea can’t be drawn. Try describing it differently."
            case .limit(let message): return message
            case .badKey: return "OpenAI didn’t accept that key. Check it in Settings."
            case .offline: return "You seem to be offline. Try again when you’re connected."
            case .server: return "The picture couldn’t be made right now. Try again in a moment."
            }
        }
    }

    static let ideaLimit = 200

    /// The app's own server, set at build time. Empty until one is deployed.
    static let serverURL: URL? = {
        let value = Bundle.main.object(forInfoDictionaryKey: "PictureServerURL") as? String ?? ""
        guard let url = URL(string: value.trimmingCharacters(in: .whitespaces)), url.scheme == "https" else { return nil }
        return url
    }()

    @MainActor static var isReady: Bool { serverURL != nil || OwnKey.value != nil }

    static func make(word: Word, idea: String, installID: String) async throws -> UIImage {
        let idea = String(idea.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ideaLimit))
        let data: Data
        do {
            if let key = OwnKey.value {
                data = try await direct(word: word, idea: idea, key: key)
            } else if let serverURL {
                data = try await viaServer(serverURL, word: word, idea: idea, installID: installID)
            } else {
                throw Failure.notSetUp
            }
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) ? Failure.offline : Failure.server
        }
        guard let image = UIImage(data: data) else { throw Failure.server }
        return image
    }

    // MARK: Through the server

    private struct ServerError: Decodable { let error: String; let message: String? }

    private static func viaServer(_ base: URL, word: Word, idea: String, installID: String) async throws -> Data {
        var request = URLRequest(url: base.appending(path: "v1/pictures"), timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body = ["install": installID, "word": word.fr, "meaning": word.shortMeaning, "idea": idea]
        if DCDevice.current.isSupported, let token = try? await DCDevice.current.generateToken() {
            body["deviceToken"] = token.base64EncodedString()
        }
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200 { return data }
        let error = try? JSONDecoder().decode(ServerError.self, from: data)
        switch error?.error {
        case "refused": throw Failure.refused
        case "limit": throw Failure.limit(error?.message ?? "That’s all the pictures for today. More tomorrow!")
        default: throw Failure.server
        }
    }

    // MARK: With the learner's own key

    private struct ImageReply: Decodable { struct Item: Decodable { let b64_json: String? }; let data: [Item] }
    private struct ModerationReply: Decodable { struct Item: Decodable { let flagged: Bool }; let results: [Item] }
    private struct APIError: Decodable { struct Detail: Decodable { let code: String?; let type: String? }; let error: Detail }

    /// Tried in order, so that a retired model does not break the feature.
    private static let models = ["gpt-image-1-mini", "gpt-image-2"]

    static func prompt(word: Word, idea: String) -> String {
        let scene = idea.isEmpty ? "Show the meaning in one clear, funny, memorable scene." : "Scene chosen by the learner: \(idea)"
        return """
        A bright, friendly illustration for a vocabulary flashcard, suitable for all ages. It helps a learner remember that the \
        French word "\(word.fr)" means "\(word.shortMeaning)". \(scene) One clear subject, simple background, no text, letters or numbers.
        """
    }

    private static func direct(word: Word, idea: String, key: String) async throws -> Data {
        if !idea.isEmpty {
            let (data, status) = try await post("moderations", ["model": "omni-moderation-latest", "input": idea], key: key)
            if status == 401 { throw Failure.badKey }
            guard status == 200, let reply = try? JSONDecoder().decode(ModerationReply.self, from: data) else { throw Failure.server }
            if reply.results.contains(where: \.flagged) { throw Failure.refused }
        }
        for model in models {
            let body: [String: Any] = ["model": model, "prompt": prompt(word: word, idea: idea), "size": "1024x1024", "quality": "low",
                                       "output_format": "jpeg", "n": 1]
            let (data, status) = try await post("images/generations", body, key: key)
            if status == 200, let text = try? JSONDecoder().decode(ImageReply.self, from: data).data.first?.b64_json,
               let image = Data(base64Encoded: text) { return image }
            let code = (try? JSONDecoder().decode(APIError.self, from: data))?.error.code ?? ""
            if status == 401 { throw Failure.badKey }
            if status == 429 { throw Failure.limit("Your OpenAI account is out of credit or over its limit.") }
            if code.contains("moderation") || code.contains("content_policy") { throw Failure.refused }
            if !code.contains("model") && status != 404 && status != 403 { throw Failure.server }
        }
        throw Failure.server
    }

    private static func post(_ path: String, _ body: [String: Any], key: String) async throws -> (Data, Int) {
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/\(path)")!, timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// The learner's own OpenAI key, kept in the Keychain on this device only.
enum OwnKey {
    private static let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "openai", kSecAttrAccount: "key"]

    static var value: String? {
        var q = query
        q[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func set(_ key: String?) -> Bool {
        SecItemDelete(query as CFDictionary)
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else { return true }
        var q = query
        q[kSecValueData] = Data(key.utf8)
        q[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}

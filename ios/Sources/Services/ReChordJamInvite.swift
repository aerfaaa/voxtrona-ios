import Foundation

/// Exact public invite URL contract shared by ReChord clients.
enum ReChordJamInvite {
    static let origin = "https://bitchord.kushagrasingh.in"
    static let codeLength = 6

    static func parse(_ value: String?) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let prefix = origin + "/invite/"
        guard text.range(of: prefix, options: [.anchored, .caseInsensitive]) != nil else { return nil }
        let suffix = String(text.dropFirst(prefix.count))
        let code = suffix.components(separatedBy: "?").first?
            .components(separatedBy: "#").first ?? ""
        guard code.count == codeLength,
              code.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }) else {
            return nil
        }
        return code.uppercased()
    }

    static func url(code: String) -> String {
        origin + "/invite/" + code.uppercased()
    }
}

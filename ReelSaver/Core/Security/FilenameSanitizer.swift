import Foundation

/// Sanitizes filenames before writing MP4 files to disk (prevents path traversal & illegal characters).
enum FilenameSanitizer {
    private static let maxLength = 64

    static func sanitizeVideoFileName(_ rawTitle: String?, fallbackPrefix: String = "reelsaver") -> String {
        var cleaned = (rawTitle ?? "").precomposedStringWithCompatibilityMapping
            .replacingOccurrences(of: "..", with: "")

        let forbidden = CharacterSet(charactersIn: "\\/:*?\"<>|").union(.controlCharacters)
        cleaned = cleaned.components(separatedBy: forbidden).joined(separator: "_")

        let collapsed = cleaned
            .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "_")))
            .filter { !$0.isEmpty }
            .joined(separator: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: "_. "))

        let truncated = String(collapsed.prefix(maxLength))
            .trimmingCharacters(in: CharacterSet(charactersIn: "_. "))

        var base = truncated.isEmpty ? "\(fallbackPrefix)_\(Int(Date().timeIntervalSince1970))" : truncated
        if base.lowercased().hasSuffix(".mp4") {
            base = String(base.dropLast(4))
            if base.isEmpty {
                base = "\(fallbackPrefix)_\(Int(Date().timeIntervalSince1970))"
            }
        }
        return "\(base).mp4"
    }
}

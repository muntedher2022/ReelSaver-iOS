import Foundation

enum UrlValidationResult {
    case valid(sanitizedUrl: String, host: String, platform: Platform)
    case invalid(AppError)
}

/// Strict URL validator & SSRF / Open-Redirect gatekeeper for iOS.
/// Enforces HTTPS-only, rejects IP literals/localhost/punycode/userinfo/non-443 ports,
/// and validates platform allowlists + trusted media CDN domains.
enum UrlValidator {
    static let maxUrlLength = 2048
    static let tiktokFallbackApiHost = "www.tikwm.com"
    static let twitterApiHost = "api.fxtwitter.com"
    static let instagramResolverHost = "www.kkinstagram.com"

    private static let trustedMetadataApiHosts: Set<String> = [
        tiktokFallbackApiHost,
        twitterApiHost,
        instagramResolverHost
    ]

    private static let facebookAllowedHosts: Set<String> = [
        "facebook.com", "www.facebook.com", "m.facebook.com",
        "web.facebook.com", "mbasic.facebook.com", "fb.watch", "www.fb.watch"
    ]

    private static let tiktokAllowedHosts: Set<String> = [
        "tiktok.com", "www.tiktok.com", "m.tiktok.com",
        "vm.tiktok.com", "vt.tiktok.com"
    ]

    private static let instagramAllowedHosts: Set<String> = [
        "instagram.com", "www.instagram.com", "m.instagram.com",
        "instagr.am", "www.instagr.am"
    ]

    private static let twitterAllowedHosts: Set<String> = [
        "twitter.com", "www.twitter.com", "mobile.twitter.com",
        "x.com", "www.x.com", "mobile.x.com"
    ]

    private static let pinterestAllowedHosts: Set<String> = [
        "pinterest.com", "www.pinterest.com", "m.pinterest.com",
        "pin.it", "www.pin.it"
    ]

    private static let youtubeAllowedHosts: Set<String> = [
        "youtube.com", "www.youtube.com", "m.youtube.com",
        "music.youtube.com", "youtu.be", "www.youtu.be"
    ]

    private static let trustedMediaCdnSuffixes: Set<String> = [
        "fbcdn.net", "fbsbx.com", "facebook.com", "fb.watch",
        "cdninstagram.com", "instagram.com", "instagr.am",
        "tiktokcdn.com", "tiktokcdn-us.com", "tiktokcdn-eu.com", "tiktokcdn-in.com",
        "tiktokv.com", "tiktokv.us", "tiktokv.eu", "tiktokw.us", "tiktokw.eu",
        "tiktok.com", "muscdn.com", "ibytedtos.com", "byteoversea.com",
        "ttwstatic.com", "akamaized.net",
        "twimg.com", "twitter.com", "x.com",
        "pinimg.com", "pinterest.com", "pin.it",
        "googlevideo.com", "ytimg.com", "ggpht.com", "youtube.com", "youtu.be"
    ]

    static func validateInputUrl(_ rawInput: String) -> UrlValidationResult {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxUrlLength else {
            return .invalid(.invalidUrl)
        }
        if trimmed.contains("\\") || trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil ||
            trimmed.rangeOfCharacter(from: .controlCharacters) != nil {
            return .invalid(.invalidUrl)
        }

        guard let components = URLComponents(string: trimmed) else {
            return .invalid(.invalidUrl)
        }

        guard let scheme = components.scheme?.lowercased(), scheme == "https" else {
            return .invalid(.insecureScheme)
        }

        if components.user != nil || components.password != nil {
            return .invalid(.untrustedHost)
        }

        if let port = components.port, port != 443 {
            return .invalid(.untrustedHost)
        }

        guard let host = components.host?.lowercased(), isSafePublicHostname(host) else {
            return .invalid(.untrustedHost)
        }

        let path = components.percentEncodedPath
        let query = components.percentEncodedQuery ?? ""

        let platform: Platform?
        if facebookAllowedHosts.contains(host) {
            platform = detectFacebookPlatform(host: host, path: path, query: query)
        } else if tiktokAllowedHosts.contains(host) {
            platform = detectTikTokPlatform(host: host, path: path)
        } else if instagramAllowedHosts.contains(host) {
            platform = detectInstagramPlatform(path: path)
        } else if twitterAllowedHosts.contains(host) {
            platform = detectTwitterPlatform(path: path)
        } else if isPinterestHost(host) {
            platform = detectPinterestPlatform(host: host, path: path)
        } else if youtubeAllowedHosts.contains(host) {
            platform = detectYouTubePlatform(host: host, path: path, query: query)
        } else {
            return .invalid(.untrustedHost)
        }

        guard let detected = platform else {
            return .invalid(.invalidUrl)
        }

        let normalizedPath = path.isEmpty ? "/" : path
        let canonical = query.isEmpty
            ? "https://\(host)\(normalizedPath)"
            : "https://\(host)\(normalizedPath)?\(query)"
        return .valid(sanitizedUrl: canonical, host: host, platform: detected)
    }

    static func detectPlatformOrNull(_ rawInput: String) -> Platform? {
        if case let .valid(_, _, platform) = validateInputUrl(rawInput) {
            return platform
        }
        return nil
    }

    static func isAllowedNetworkTarget(_ rawUrl: String) -> Bool {
        guard let host = extractSafeHttpsHost(rawUrl) else { return false }
        if trustedMetadataApiHosts.contains(host) { return true }
        if isPinterestRegionalHost(host) { return true }
        return matchesTrustedCdn(host)
    }

    static func isAllowedMediaStreamUrl(_ rawUrl: String) -> Bool {
        guard let host = extractSafeHttpsHost(rawUrl) else { return false }
        return matchesTrustedCdn(host)
    }

    static func extractFirstSupportedUrl(from text: String?) -> String? {
        guard let text = text, !text.isEmpty else { return nil }
        guard let regex = try? NSRegularExpression(pattern: "https://[^\\s<>\"'\\)\\]]+") else { return nil }
        let nsRange = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: nsRange) {
            if let range = Range(match.range, in: text) {
                let candidate = String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;!?"))
                if case .valid = validateInputUrl(candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    static func isSafePublicHostname(_ host: String) -> Bool {
        guard !host.isEmpty, host.count <= 253 else { return false }
        if host.hasSuffix(".") || host.contains(":") || host.hasPrefix("[") { return false }
        if host == "localhost" || host.hasSuffix(".localhost") ||
            host.hasSuffix(".local") || host.hasSuffix(".internal") {
            return false
        }
        if host.contains("xn--") { return false }
        if matches("^[0-9.xXa-fA-F]+$", in: host) { return false }
        if !matches("^[a-z0-9-]+(\\.[a-z0-9-]+)+$", in: host) { return false }

        let labels = host.split(separator: ".")
        for label in labels {
            if label.isEmpty || label.count > 63 || label.hasPrefix("-") || label.hasSuffix("-") {
                return false
            }
        }
        if let last = labels.last, last.allSatisfy({ $0.isNumber }) {
            return false
        }
        return true
    }

    private static func extractSafeHttpsHost(_ rawUrl: String) -> String? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxUrlLength else { return nil }
        if trimmed.contains("\\") || trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil ||
            trimmed.rangeOfCharacter(from: .controlCharacters) != nil {
            return nil
        }
        guard let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "https",
              components.user == nil,
              components.password == nil,
              components.port == nil || components.port == 443,
              let host = components.host?.lowercased(),
              isSafePublicHostname(host) else {
            return nil
        }
        return host
    }

    private static func matchesTrustedCdn(_ host: String) -> Bool {
        trustedMediaCdnSuffixes.contains { suffix in
            host == suffix || host.hasSuffix(".\(suffix)")
        }
    }

    private static func isPinterestHost(_ host: String) -> Bool {
        pinterestAllowedHosts.contains(host) || isPinterestRegionalHost(host)
    }

    private static func isPinterestRegionalHost(_ host: String) -> Bool {
        matches("^(?:[a-z]{2,3}\\.)?pinterest\\.(?:com|co\\.uk|ca|de|fr|es|it|jp|com\\.au|com\\.mx|cl|ru|ph|nz|ie|at|ch|se|dk|pt|kr)$", in: host)
    }

    private static func detectFacebookPlatform(host: String, path: String, query: String) -> Platform? {
        if host == "fb.watch" || host == "www.fb.watch" {
            return matches("^/[A-Za-z0-9._-]{3,}/?$", in: path) ? .facebook : nil
        }
        if matches("^/(reel|reels|share/r)/[A-Za-z0-9._-]+/?$", in: path) {
            return .facebookReels
        }
        if matches("^(/watch/?|/watch/live/?|/share/v/[A-Za-z0-9._-]+/?|/[^/]+/videos/[0-9]+/?|/video\\.php)$", in: path, caseInsensitive: true) {
            if path.hasPrefix("/watch") || path.lowercased() == "/video.php" {
                let hasV = query.split(separator: "&").contains { param in
                    let parts = param.split(separator: "=", maxSplits: 1)
                    guard parts.count == 2 else { return false }
                    return (parts[0] == "v" || parts[0] == "story_fbid") && !parts[1].isEmpty
                }
                return hasV ? .facebook : nil
            }
            return .facebook
        }
        return nil
    }

    private static func detectTikTokPlatform(host: String, path: String) -> Platform? {
        if host == "vm.tiktok.com" || host == "vt.tiktok.com" {
            return matches("^/[A-Za-z0-9_-]{5,}/?$", in: path) ? .tiktok : nil
        }
        guard !path.isEmpty, path != "/" else { return nil }
        return matches("^(/(@[A-Za-z0-9._-]+/(video|photo)/[0-9]+|t/[A-Za-z0-9]+|v/[0-9]+\\.html|embed/v2/[0-9]+)|/[A-Za-z0-9_-]{5,})/?$", in: path)
            ? .tiktok : nil
    }

    private static func detectInstagramPlatform(path: String) -> Platform? {
        matches("^/(?:[A-Za-z0-9._]+/)?(?:reel|reels|p|tv|share/reel|share/p|share)/[A-Za-z0-9._-]+/?$", in: path, caseInsensitive: true)
            ? .instagram : nil
    }

    private static func detectTwitterPlatform(path: String) -> Platform? {
        matches("^/(?:i/web|i|[A-Za-z0-9_]{1,30})/status(?:es)?/[0-9]{5,25}(?:/(?:video|photo)/[0-9]+)?/?$", in: path, caseInsensitive: true)
            ? .twitter : nil
    }

    private static func detectPinterestPlatform(host: String, path: String) -> Platform? {
        if host == "pin.it" || host == "www.pin.it" {
            return matches("^/[A-Za-z0-9._-]{4,}/?$", in: path) ? .pinterest : nil
        }
        return matches("^/pin/[A-Za-z0-9._-]+/?$", in: path, caseInsensitive: true) ? .pinterest : nil
    }

    private static func detectYouTubePlatform(host: String, path: String, query: String) -> Platform? {
        if host == "youtu.be" || host == "www.youtu.be" {
            let trimmedId = path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).split(separator: "/").first.map(String.init) ?? ""
            return matches("^[A-Za-z0-9_-]{11}$", in: trimmedId) ? .youtube : nil
        }
        if matches("^/(?:shorts|live|embed|v)/([A-Za-z0-9_-]{11})(?:/.*)?$", in: path) {
            return .youtube
        }
        if path == "/watch" || path == "/watch/" {
            let vParam = query.split(separator: "&")
                .first { $0.hasPrefix("v=") }
                .map { String($0.dropFirst(2)) }
            if let v = vParam, matches("^[A-Za-z0-9_-]{11}$", in: v) {
                return .youtube
            }
        }
        return nil
    }

    private static func matches(_ pattern: String, in text: String, caseInsensitive: Bool = false) -> Bool {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }
}

import Foundation

/// Resolves public video metadata and direct HTTPS MP4 streams across all 6 supported platforms
/// (Facebook / Reels, TikTok, Instagram, Twitter / X, Pinterest, and YouTube) with strict CDN allowlists.
final class MediaResolverService {
    private let http = HardenedHttpClient.shared

    func resolve(rawUrl: String) async -> Result<VideoMetadata, AppError> {
        switch UrlValidator.validateInputUrl(rawUrl) {
        case .invalid(let error):
            return .failure(error)
        case .valid(let sanitized, _, let platform):
            do {
                let meta: VideoMetadata
                switch platform {
                case .facebook, .facebookReels:
                    meta = try await resolveFacebook(url: sanitized, initialPlatform: platform)
                case .tiktok:
                    meta = try await resolveTikTok(url: sanitized)
                case .instagram:
                    meta = try await resolveInstagram(url: sanitized)
                case .twitter:
                    meta = try await resolveTwitter(url: sanitized)
                case .pinterest:
                    meta = try await resolvePinterest(url: sanitized)
                case .youtube:
                    meta = try await resolveYouTube(url: sanitized)
                }
                return .success(meta)
            } catch let err as AppError {
                return .failure(err)
            } catch {
                return .failure(.networkError)
            }
        }
    }

    // MARK: - Facebook / Facebook Reels

    private func resolveFacebook(url: String, initialPlatform: Platform) async throws -> VideoMetadata {
        let headers = [
            "User-Agent": HardenedHttpClient.browserUserAgent,
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.9,ar;q=0.8",
            "Sec-Fetch-Mode": "navigate",
            "Sec-Fetch-Site": "none",
            "Sec-Fetch-Dest": "document"
        ]
        let (data, resp, finalUrl) = try await http.fetchData(urlString: url, headers: headers, maxBytes: 6 * 1024 * 1024)
        if resp.statusCode == 401 || resp.statusCode == 404 { throw AppError.privateVideo }
        if resp.statusCode == 429 { throw AppError.rateLimited }
        guard (200...299).contains(resp.statusCode) else { throw AppError.networkError }

        let html = String(decoding: data, as: UTF8.self)
        let targetId = firstCapture(in: finalUrl, patterns: ["/reel/([0-9]+)", "/videos/([0-9]+)", "[?&]v=([0-9]+)"])

        let hd = findNearTarget(html: html, key: "browser_native_hd_url", targetId: targetId)
            ?? findNearTarget(html: html, key: "playable_url_quality_hd", targetId: targetId)
        let sd = findNearTarget(html: html, key: "browser_native_sd_url", targetId: targetId)
            ?? findNearTarget(html: html, key: "playable_url", targetId: targetId)

        var qualities: [VideoQualityOption] = []
        var seen = Set<String>()

        func addStream(id: String, label: String, height: Int, raw: String?) {
            guard let raw = raw else { return }
            let clean = unescapeJsonUrl(raw)
            guard !clean.isEmpty, seen.insert(clean).inserted, UrlValidator.isAllowedMediaStreamUrl(clean) else { return }
            qualities.append(VideoQualityOption(id: id, label: label, resolutionHeight: height, downloadUrl: clean, isNoWatermark: true))
        }

        addStream(id: "fb_hd", label: "HD 1080p / 720p", height: 1080, raw: hd)
        addStream(id: "fb_sd", label: "SD 480p", height: 480, raw: sd)
        if qualities.isEmpty {
            addStream(id: "fb_og_hd", label: "HD", height: 720, raw: extractMetaTag(html, property: "og:video:secure_url"))
            addStream(id: "fb_og_sd", label: "SD", height: 480, raw: extractMetaTag(html, property: "og:video"))
        }

        if qualities.isEmpty {
            let lower = html.lowercased()
            if lower.contains("this content isn't available") || lower.contains("you must log in to continue") {
                throw AppError.privateVideo
            }
            throw AppError.streamUnavailable
        }

        let rawTitle = extractMetaTag(html, property: "og:title").map(decodeHtmlEntities) ?? "Facebook Video"
        let (title, author) = splitFacebookTitle(rawTitle)
        let thumb = extractMetaTag(html, property: "og:image")
            .map(decodeHtmlEntities)
            .flatMap { UrlValidator.isAllowedMediaStreamUrl($0) ? $0 : nil }

        let durMsStr = firstCapture(in: html, patterns: ["\"playable_duration_in_ms\"\\s*:\\s*([0-9]+)"])
        let durationSec = durMsStr.flatMap(Int64.init).map { $0 / 1000 }.flatMap { $0 > 0 ? $0 : nil }
        let resolvedPlatform: Platform = finalUrl.contains("/reel/") ? .facebookReels : initialPlatform

        return VideoMetadata(
            sourceUrl: finalUrl,
            platform: resolvedPlatform,
            title: String((title.isEmpty ? "Facebook Video" : title).prefix(140)),
            author: String((author.isEmpty ? "Facebook" : author).prefix(64)),
            thumbnailUrl: thumb,
            durationSeconds: durationSec,
            qualities: qualities
        )
    }

    // MARK: - TikTok

    private func resolveTikTok(url: String) async throws -> VideoMetadata {
        // Layer 1: Hardened HTTPS public metadata API returning cookie-free TikTok CDN URLs
        if let encoded = url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            let apiUrl = "https://\(UrlValidator.tiktokFallbackApiHost)/api/?url=\(encoded)&hd=1"
            do {
                let (data, resp, _) = try await http.fetchData(
                    urlString: apiUrl,
                    headers: [
                        "User-Agent": HardenedHttpClient.browserUserAgent,
                        "Accept": "application/json"
                    ],
                    maxBytes: 512 * 1024
                )
                if resp.statusCode == 429 { throw AppError.rateLimited }
                if (200...299).contains(resp.statusCode),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let code = obj["code"] as? Int ?? -1
                    if code == 0, let d = obj["data"] as? [String: Any] {
                        var qualities: [VideoQualityOption] = []
                        var seen = Set<String>()

                        func add(_ id: String, _ label: String, _ height: Int, _ raw: String?, _ size: Int64?, _ noWm: Bool) {
                            guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                                  !s.isEmpty, seen.insert(s).inserted,
                                  UrlValidator.isAllowedMediaStreamUrl(s) else { return }
                            qualities.append(VideoQualityOption(
                                id: id, label: label, resolutionHeight: height,
                                downloadUrl: s, fileSizeBytes: (size ?? 0) > 0 ? size : nil, isNoWatermark: noWm
                            ))
                        }

                        let hdSize = (d["hd_size"] as? NSNumber)?.int64Value
                        let sdSize = (d["size"] as? NSNumber)?.int64Value
                        add("tt_hd", "HD 1080p", 1080, d["hdplay"] as? String, hdSize ?? sdSize, true)
                        add("tt_sd", "HD 720p", 720, d["play"] as? String, sdSize, true)
                        add("tt_wm", "Original (TikTok)", 720, d["wmplay"] as? String, nil, false)

                        if !qualities.isEmpty {
                            let cover = ((d["cover"] as? String) ?? (d["origin_cover"] as? String))
                                .flatMap { UrlValidator.isAllowedMediaStreamUrl($0) ? $0 : nil }
                            let authorObj = d["author"] as? [String: Any]
                            let author = (authorObj?["nickname"] as? String)
                                ?? (authorObj?["unique_id"] as? String) ?? "TikTok Creator"
                            let title = (d["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                            let duration = (d["duration"] as? NSNumber)?.int64Value
                            return VideoMetadata(
                                sourceUrl: url,
                                platform: .tiktok,
                                title: String(((title?.isEmpty == false ? title! : "TikTok Video")).prefix(140)),
                                author: String(author.prefix(64)),
                                thumbnailUrl: cover,
                                durationSeconds: (duration ?? 0) > 0 ? duration : nil,
                                qualities: qualities
                            )
                        }
                    } else {
                        let msg = (obj["msg"] as? String ?? "").lowercased()
                        if msg.contains("private") || msg.contains("not found") || msg.contains("deleted") {
                            throw AppError.privateVideo
                        }
                        if msg.contains("limit") || msg.contains("rate") {
                            throw AppError.rateLimited
                        }
                    }
                }
            } catch let err as AppError where err == .privateVideo {
                throw err
            } catch {
                // Fall through to Layer 2 direct HTML parser
            }
        }

        // Layer 2: Direct TikTok HTML __UNIVERSAL_DATA_FOR_REHYDRATION__
        let (data, resp, finalUrl) = try await http.fetchData(
            urlString: url,
            headers: [
                "User-Agent": HardenedHttpClient.browserUserAgent,
                "Accept": "text/html,application/xhtml+xml"
            ],
            maxBytes: 2 * 1024 * 1024
        )
        if resp.statusCode == 404 || resp.statusCode == 401 { throw AppError.privateVideo }
        if resp.statusCode == 429 { throw AppError.rateLimited }
        guard (200...299).contains(resp.statusCode) else { throw AppError.streamUnavailable }

        let html = String(decoding: data, as: UTF8.self)
        guard let jsonStr = firstCapture(
            in: html,
            patterns: ["<script[^>]+id=[\"']__UNIVERSAL_DATA_FOR_REHYDRATION__[\"'][^>]*>([\\s\\S]*?)</script>"]
        ),
        let rawData = jsonStr.data(using: .utf8),
        let root = try? JSONSerialization.jsonObject(with: rawData) as? [String: Any],
        let scope = root["__DEFAULT_SCOPE__"] as? [String: Any],
        let detail = scope["webapp.video-detail"] as? [String: Any],
        let itemInfo = detail["itemInfo"] as? [String: Any],
        let item = itemInfo["itemStruct"] as? [String: Any],
        let video = item["video"] as? [String: Any] else {
            throw AppError.streamUnavailable
        }

        var qualities: [VideoQualityOption] = []
        if let playAddr = video["playAddr"] as? String, UrlValidator.isAllowedMediaStreamUrl(playAddr) {
            qualities.append(VideoQualityOption(id: "tt_play", label: "HD 720p", resolutionHeight: 720, downloadUrl: playAddr, isNoWatermark: true))
        }
        guard !qualities.isEmpty else { throw AppError.streamUnavailable }

        let desc = (item["desc"] as? String) ?? "TikTok Video"
        let author = ((item["author"] as? [String: Any])?["nickname"] as? String) ?? "TikTok Creator"
        let cover = (video["cover"] as? String).flatMap { UrlValidator.isAllowedMediaStreamUrl($0) ? $0 : nil }
        let duration = (video["duration"] as? NSNumber)?.int64Value

        return VideoMetadata(
            sourceUrl: finalUrl,
            platform: .tiktok,
            title: String(desc.prefix(140)),
            author: String(author.prefix(64)),
            thumbnailUrl: cover,
            durationSeconds: (duration ?? 0) > 0 ? duration : nil,
            qualities: qualities
        )
    }

    // MARK: - Instagram

    private func resolveInstagram(url: String) async throws -> VideoMetadata {
        // Step 1: Canonical URL & OpenGraph metadata (title/author/thumbnail)
        var finalUrl = url
        var ogTitle: String?
        var ogThumb: String?

        if let (data, resp, resolvedUrl) = try? await http.fetchData(
            urlString: url,
            headers: [
                "User-Agent": "facebookexternalhit/1.1",
                "Accept": "text/html,application/xhtml+xml"
            ],
            maxBytes: 2 * 1024 * 1024
        ) {
            finalUrl = resolvedUrl
            if resp.statusCode == 404 { throw AppError.privateVideo }
            if (200...299).contains(resp.statusCode) {
                let html = String(decoding: data, as: UTF8.self)
                ogTitle = extractMetaTag(html, property: "og:title").map(decodeHtmlEntities)
                ogThumb = extractMetaTag(html, property: "og:image")
                    .map(decodeHtmlEntities)
                    .flatMap { UrlValidator.isAllowedMediaStreamUrl($0) ? $0 : nil }
            }
        }

        guard let shortcode = firstCapture(
            in: finalUrl,
            patterns: ["/(?:reel|reels|p|tv)/([A-Za-z0-9_-]{5,30})"]
        ) ?? firstCapture(
            in: url,
            patterns: ["/(?:reel|reels|p|tv)/([A-Za-z0-9_-]{5,30})"]
        ) else {
            throw AppError.streamUnavailable
        }

        let segment = (finalUrl.lowercased().contains("/reel") || url.lowercased().contains("/reel")) ? "reel" : "p"
        let resolverUrl = "https://\(UrlValidator.instagramResolverHost)/\(segment)/\(shortcode)/"

        let (_, resp, streamUrl) = try await http.fetchData(
            urlString: resolverUrl,
            headers: [
                "User-Agent": "TelegramBot (like TwitterBot)",
                "Range": "bytes=0-0",
                "Accept": "video/mp4,*/*"
            ],
            maxBytes: 1024
        )

        let contentType = resp.value(forHTTPHeaderField: "Content-Type") ?? ""
        guard (resp.statusCode == 200 || resp.statusCode == 206),
              contentType.lowercased().hasPrefix("video/"),
              UrlValidator.isAllowedMediaStreamUrl(streamUrl) else {
            throw AppError.streamUnavailable
        }

        let totalBytes = parseContentRangeTotal(resp.value(forHTTPHeaderField: "Content-Range"))
        let (efgDuration, efgHeight) = parseMetaEfg(streamUrl)
        let height = (efgHeight ?? 720) >= 1000 ? 1080 : 720
        let (title, author) = parseInstagramOgTitle(ogTitle)

        return VideoMetadata(
            sourceUrl: finalUrl,
            platform: .instagram,
            title: String((title.isEmpty ? "Instagram Reel" : title).prefix(140)),
            author: String((author.isEmpty ? "Instagram" : author).prefix(64)),
            thumbnailUrl: ogThumb,
            durationSeconds: efgDuration,
            qualities: [
                VideoQualityOption(
                    id: "ig_hd",
                    label: "HD \(height)p",
                    resolutionHeight: height,
                    downloadUrl: streamUrl,
                    fileSizeBytes: totalBytes,
                    isNoWatermark: true
                )
            ]
        )
    }

    // MARK: - Twitter / X

    private func resolveTwitter(url: String) async throws -> VideoMetadata {
        guard let tweetId = firstCapture(in: url, patterns: ["/status(?:es)?/([0-9]{5,25})"]) else {
            throw AppError.invalidUrl
        }

        let apiUrl = "https://\(UrlValidator.twitterApiHost)/i/status/\(tweetId)"
        let (data, resp, _) = try await http.fetchData(
            urlString: apiUrl,
            headers: [
                "User-Agent": "ReelSaver/1.1 (+https://reelsaver.app)",
                "Accept": "application/json"
            ],
            maxBytes: 512 * 1024
        )
        if resp.statusCode == 401 || resp.statusCode == 404 { throw AppError.privateVideo }
        if resp.statusCode == 429 { throw AppError.rateLimited }
        guard (200...299).contains(resp.statusCode),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tweet = root["tweet"] as? [String: Any],
              let media = tweet["media"] as? [String: Any],
              let videos = media["videos"] as? [[String: Any]],
              let firstVideo = videos.first else {
            throw AppError.streamUnavailable
        }

        var qualities: [VideoQualityOption] = []
        var seen = Set<String>()

        if let variants = firstVideo["variants"] as? [[String: Any]] {
            let sorted = variants
                .filter { (($0["content_type"] as? String)?.lowercased() == "video/mp4") }
                .sorted { (($0["bitrate"] as? NSNumber)?.int64Value ?? 0) > (($1["bitrate"] as? NSNumber)?.int64Value ?? 0) }

            for (idx, v) in sorted.enumerated() {
                guard let vUrl = v["url"] as? String,
                      UrlValidator.isAllowedMediaStreamUrl(vUrl) else { continue }
                let height = inferTwitterHeight(url: vUrl, bitrate: (v["bitrate"] as? NSNumber)?.int64Value)
                let label = height >= 720 ? "HD \(height)p" : "SD \(height)p"
                if seen.insert(label).inserted {
                    qualities.append(VideoQualityOption(id: "x_\(idx)", label: label, resolutionHeight: height, downloadUrl: vUrl, isNoWatermark: true))
                }
            }
        }

        if qualities.isEmpty, let direct = firstVideo["url"] as? String, UrlValidator.isAllowedMediaStreamUrl(direct) {
            qualities.append(VideoQualityOption(id: "x_main", label: "HD 720p", resolutionHeight: 720, downloadUrl: direct, isNoWatermark: true))
        }

        guard !qualities.isEmpty else { throw AppError.streamUnavailable }

        let thumb = (firstVideo["thumbnail_url"] as? String).flatMap { UrlValidator.isAllowedMediaStreamUrl($0) ? $0 : nil }
        let authorObj = tweet["author"] as? [String: Any]
        let author = (authorObj?["name"] as? String) ?? (authorObj?["screen_name"] as? String).map { "@\($0)" } ?? "X"
        let text = (tweet["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let dur = (firstVideo["duration"] as? NSNumber)?.int64Value

        return VideoMetadata(
            sourceUrl: url,
            platform: .twitter,
            title: String(((text?.isEmpty == false ? text! : "X / Twitter Video")).prefix(140)),
            author: String(author.prefix(64)),
            thumbnailUrl: thumb,
            durationSeconds: (dur ?? 0) > 0 ? dur : nil,
            qualities: qualities
        )
    }

    // MARK: - Pinterest

    private func resolvePinterest(url: String) async throws -> VideoMetadata {
        let (data, resp, finalUrl) = try await http.fetchData(
            urlString: url,
            headers: [
                "User-Agent": HardenedHttpClient.browserUserAgent,
                "Accept": "text/html,application/xhtml+xml"
            ],
            maxBytes: 4 * 1024 * 1024
        )
        if resp.statusCode == 401 || resp.statusCode == 404 { throw AppError.privateVideo }
        if resp.statusCode == 429 { throw AppError.rateLimited }
        guard (200...299).contains(resp.statusCode) else { throw AppError.networkError }

        let html = String(decoding: data, as: UTF8.self)
        var qualities: [VideoQualityOption] = []
        var seenUrls = Set<String>()
        var seenLabels = Set<String>()

        func add(_ id: String, _ label: String, _ height: Int, _ raw: String?) {
            guard let raw = raw else { return }
            let clean = unescapeJsonUrl(raw)
            guard !clean.isEmpty, seenUrls.insert(clean).inserted,
                  seenLabels.insert(label).inserted,
                  UrlValidator.isAllowedMediaStreamUrl(clean) else { return }
            qualities.append(VideoQualityOption(id: id, label: label, resolutionHeight: height, downloadUrl: clean, isNoWatermark: true))
        }

        let profiles: [(String, String, Int)] = [
            ("V_1080P", "HD 1080p", 1080),
            ("V_720P", "HD 720p", 720),
            ("V_EXP7", "HD 720p", 720),
            ("V_480P", "SD 480p", 480)
        ]
        for (idx, p) in profiles.enumerated() {
            let pattern = "\"\(p.0)\"\\s*:\\s*\\{[^{}]{0,400}\"url\"\\s*:\\s*\"(https?:[^\"]+\\.mp4[^\"]*)\""
            if let found = firstCapture(in: html, patterns: [pattern]) {
                add("pin_\(idx)", p.1, p.2, found)
            }
        }

        if let ld = firstCapture(in: html, patterns: ["\"contentUrl\"\\s*:\\s*\"(https?:[^\"]+\\.mp4[^\"]*)\""]) {
            add("pin_ld", "HD 720p", 720, ld)
        }

        if qualities.isEmpty {
            let directPattern = "https://v[0-9a-z-]*\\.pinimg\\.com/[^\"'\\s\\\\<>]+\\.mp4(?:\\?[^\"'\\s\\\\<>]*)?"
            if let regex = try? NSRegularExpression(pattern: directPattern) {
                let nsRange = NSRange(html.startIndex..., in: html)
                for (idx, match) in regex.matches(in: html, range: nsRange).prefix(4).enumerated() {
                    if let r = Range(match.range, in: html) {
                        let u = String(html[r])
                        let h = u.contains("1080p") ? 1080 : (u.contains("480p") ? 480 : 720)
                        add("pin_raw_\(idx)", h >= 720 ? "HD \(h)p" : "SD \(h)p", h, u)
                    }
                }
            }
        }

        guard !qualities.isEmpty else { throw AppError.streamUnavailable }

        let title = (extractMetaTag(html, property: "og:title") ?? "Pinterest Video").trimmingCharacters(in: .whitespacesAndNewlines)
        let thumb = extractMetaTag(html, property: "og:image")
            .map(decodeHtmlEntities)
            .flatMap { UrlValidator.isAllowedMediaStreamUrl($0) ? $0 : nil }
        let author = firstCapture(in: html, patterns: ["\"full_name\"\\s*:\\s*\"([^\"]{2,64})\""]) ?? "Pinterest"
        let durNum = firstCapture(in: html, patterns: ["\"duration\"\\s*:\\s*([0-9]{1,7})"]).flatMap(Int64.init)
        let durSec = durNum.map { $0 > 1000 ? $0 / 1000 : $0 }.flatMap { $0 > 0 ? $0 : nil }

        return VideoMetadata(
            sourceUrl: finalUrl,
            platform: .pinterest,
            title: String(decodeHtmlEntities(title).prefix(140)),
            author: String(decodeHtmlEntities(author).prefix(64)),
            thumbnailUrl: thumb,
            durationSeconds: durSec,
            qualities: qualities.sorted { $0.resolutionHeight > $1.resolutionHeight }
        )
    }

    // MARK: - YouTube

    private struct YtClientProfile {
        let name: String
        let idHeader: String
        let version: String
        let userAgent: String
        let useVisitorData: Bool
        let isEmbed: Bool
        let extra: [String: Any]
    }

    private func resolveYouTube(url: String) async throws -> VideoMetadata {
        guard let videoId = extractYouTubeId(url) else { throw AppError.invalidUrl }

        let visitorData = await fetchYouTubeVisitorData()
        let profiles: [YtClientProfile] = [
            YtClientProfile(
                name: "ANDROID_VR", idHeader: "28", version: "1.61.48",
                userAgent: "com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
                useVisitorData: true, isEmbed: false,
                extra: ["deviceMake": "Oculus", "deviceModel": "Quest 3", "osName": "Android", "osVersion": "12L", "androidSdkVersion": 32]
            ),
            YtClientProfile(
                name: "ANDROID_VR", idHeader: "28", version: "1.43.32",
                userAgent: "com.google.android.apps.youtube.vr.oculus/1.43.32 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1) gzip",
                useVisitorData: false, isEmbed: false,
                extra: ["deviceMake": "Oculus", "deviceModel": "Quest 3", "osName": "Android", "osVersion": "12", "androidSdkVersion": 32]
            ),
            YtClientProfile(
                name: "WEB_EMBEDDED_PLAYER", idHeader: "56", version: "1.20250310.01.00",
                userAgent: HardenedHttpClient.browserUserAgent,
                useVisitorData: true, isEmbed: true, extra: [:]
            ),
            YtClientProfile(
                name: "ANDROID", idHeader: "3", version: "20.10.38",
                userAgent: "com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip",
                useVisitorData: true, isEmbed: false,
                extra: ["osName": "Android", "osVersion": "14", "androidSdkVersion": 34]
            ),
            YtClientProfile(
                name: "IOS", idHeader: "5", version: "20.10.4",
                userAgent: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
                useVisitorData: true, isEmbed: false,
                extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"]
            )
        ]

        var fallbackMeta: VideoMetadata?
        var lastError: AppError = .streamUnavailable

        for profile in profiles {
            do {
                let meta = try await queryYouTubeClient(videoId: videoId, sourceUrl: url, profile: profile, visitorData: visitorData)
                if let first = meta.qualities.first, await isStreamPlayable(url: first.downloadUrl, userAgent: profile.userAgent) {
                    return meta
                }
                if fallbackMeta == nil { fallbackMeta = meta }
            } catch let err as AppError {
                lastError = err
            } catch {
                lastError = .networkError
            }
        }

        if let fallback = fallbackMeta { return fallback }
        throw lastError
    }

    private func fetchYouTubeVisitorData() async -> String? {
        guard let (data, resp, _) = try? await http.fetchData(
            urlString: "https://www.youtube.com/sw.js_data",
            headers: ["User-Agent": HardenedHttpClient.browserUserAgent],
            maxBytes: 256 * 1024
        ), (200...299).contains(resp.statusCode) else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        return firstCapture(in: text, patterns: ["\"(Cgt[A-Za-z0-9_%-]{10,})\""])
    }

    private func queryYouTubeClient(
        videoId: String,
        sourceUrl: String,
        profile: YtClientProfile,
        visitorData: String?
    ) async throws -> VideoMetadata {
        var clientObj: [String: Any] = [
            "clientName": profile.name,
            "clientVersion": profile.version,
            "hl": "en",
            "gl": "US"
        ]
        for (k, v) in profile.extra { clientObj[k] = v }
        if profile.useVisitorData, let vd = visitorData { clientObj["visitorData"] = vd }

        var context: [String: Any] = ["client": clientObj]
        if profile.isEmbed {
            context["thirdParty"] = ["embedUrl": "https://www.youtube.com/"]
        }

        let payload: [String: Any] = [
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true,
            "context": context
        ]
        let bodyData = try JSONSerialization.data(withJSONObject: payload)

        var headers = [
            "User-Agent": profile.userAgent,
            "Content-Type": "application/json",
            "Accept": "application/json",
            "X-YouTube-Client-Name": profile.idHeader,
            "X-YouTube-Client-Version": profile.version,
            "Origin": "https://www.youtube.com"
        ]
        if profile.useVisitorData, let vd = visitorData { headers["X-Goog-Visitor-Id"] = vd }

        let (data, resp, _) = try await http.fetchData(
            urlString: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
            method: "POST",
            headers: headers,
            body: bodyData,
            maxBytes: 2 * 1024 * 1024
        )
        if resp.statusCode == 401 || resp.statusCode == 404 { throw AppError.privateVideo }
        if resp.statusCode == 403 || resp.statusCode == 429 { throw AppError.rateLimited }
        guard (200...299).contains(resp.statusCode),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppError.streamUnavailable
        }

        let playability = root["playabilityStatus"] as? [String: Any]
        let status = playability?["status"] as? String ?? ""
        let reason = (playability?["reason"] as? String ?? "").lowercased()
        if status != "OK" {
            if reason.contains("bot") || reason.contains("confirm") { throw AppError.rateLimited }
            if status == "LOGIN_REQUIRED" || status == "UNPLAYABLE" || status == "ERROR" { throw AppError.privateVideo }
            throw AppError.streamUnavailable
        }

        let details = root["videoDetails"] as? [String: Any]
        let title = (details?["title"] as? String) ?? "YouTube Video"
        let author = (details?["author"] as? String) ?? "YouTube"
        let duration = (details?["lengthSeconds"] as? String).flatMap(Int64.init)
        let thumbs = ((details?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]) ?? []
        let bestThumb = thumbs
            .max { (($0["width"] as? Int) ?? 0) < (($1["width"] as? Int) ?? 0) }?["url"] as? String
        let safeThumb = bestThumb.flatMap { UrlValidator.isAllowedMediaStreamUrl($0) ? $0 : nil }

        guard let streaming = root["streamingData"] as? [String: Any] else {
            throw AppError.streamUnavailable
        }
        let formats = (streaming["formats"] as? [[String: Any]]) ?? []
        let adaptive = (streaming["adaptiveFormats"] as? [[String: Any]]) ?? []

        // Best AAC audio/mp4 stream for muxing with HD H.264 video
        let bestAudio = adaptive
            .filter { f in
                let mime = (f["mimeType"] as? String ?? "").lowercased()
                let u = f["url"] as? String ?? ""
                return mime.hasPrefix("audio/mp4") && UrlValidator.isAllowedMediaStreamUrl(u)
            }
            .sorted { a, b in
                let aScore = ((a["itag"] as? Int) == 140 ? 1_000_000_000 : 0) + ((a["bitrate"] as? Int) ?? 0)
                let bScore = ((b["itag"] as? Int) == 140 ? 1_000_000_000 : 0) + ((b["bitrate"] as? Int) ?? 0)
                return aScore > bScore
            }
            .first
        let audioUrl = bestAudio?["url"] as? String
        let audioSize = (bestAudio?["contentLength"] as? String).flatMap(Int64.init) ?? 0

        var qualities: [VideoQualityOption] = []
        var seenHeights = Set<Int>()

        if let audioUrl = audioUrl {
            let h264 = adaptive
                .filter { f in
                    let mime = (f["mimeType"] as? String ?? "").lowercased()
                    let u = f["url"] as? String ?? ""
                    let h = f["height"] as? Int ?? 0
                    return mime.hasPrefix("video/mp4") && mime.contains("avc1") && (480...1080).contains(h) &&
                        UrlValidator.isAllowedMediaStreamUrl(u)
                }
                .sorted { (($0["height"] as? Int) ?? 0) > (($1["height"] as? Int) ?? 0) }

            for (idx, f) in h264.enumerated() {
                let h = f["height"] as? Int ?? 0
                let bucket = h >= 1000 ? 1080 : (h >= 680 ? 720 : 480)
                guard seenHeights.insert(bucket).inserted, let vUrl = f["url"] as? String else { continue }
                let vSize = (f["contentLength"] as? String).flatMap(Int64.init) ?? 0
                let total = (vSize + audioSize) > 0 ? (vSize + audioSize) : nil
                let label = bucket == 1080 ? "HD 1080p" : (bucket == 720 ? "HD 720p" : "SD 480p")
                qualities.append(VideoQualityOption(
                    id: "yt_mux_\(idx)", label: label, resolutionHeight: bucket,
                    downloadUrl: vUrl, audioDownloadUrl: audioUrl,
                    fileSizeBytes: total, isNoWatermark: true, requiredUserAgent: profile.userAgent
                ))
            }
        }

        for (idx, f) in formats.enumerated() {
            let mime = (f["mimeType"] as? String ?? "").lowercased()
            guard mime.hasPrefix("video/mp4"),
                  let u = f["url"] as? String,
                  UrlValidator.isAllowedMediaStreamUrl(u) else { continue }
            let h = f["height"] as? Int ?? 360
            if seenHeights.insert(h).inserted {
                let size = (f["contentLength"] as? String).flatMap(Int64.init)
                let qLabel = (f["qualityLabel"] as? String) ?? "\(h)p"
                qualities.append(VideoQualityOption(
                    id: "yt_prog_\(idx)", label: "MP4 \(qLabel)", resolutionHeight: h,
                    downloadUrl: u, fileSizeBytes: size, isNoWatermark: true, requiredUserAgent: profile.userAgent
                ))
            }
        }

        guard !qualities.isEmpty else { throw AppError.streamUnavailable }

        return VideoMetadata(
            sourceUrl: sourceUrl,
            platform: .youtube,
            title: String(title.prefix(140)),
            author: String(author.prefix(64)),
            thumbnailUrl: safeThumb,
            durationSeconds: (duration ?? 0) > 0 ? duration : nil,
            qualities: qualities.sorted { $0.resolutionHeight > $1.resolutionHeight }
        )
    }

    private func isStreamPlayable(url: String, userAgent: String) async -> Bool {
        guard let (_, resp, _) = try? await http.fetchData(
            urlString: url,
            headers: [
                "User-Agent": userAgent,
                "Referer": "https://www.youtube.com/",
                "Range": "bytes=0-0"
            ],
            maxBytes: 64
        ) else { return false }
        return resp.statusCode == 200 || resp.statusCode == 206
    }

    // MARK: - Helpers

    private func extractYouTubeId(_ url: String) -> String? {
        guard let comps = URLComponents(string: url) else { return nil }
        let host = comps.host?.lowercased() ?? ""
        let path = comps.percentEncodedPath
        if host == "youtu.be" || host == "www.youtu.be" {
            let id = path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).split(separator: "/").first.map(String.init) ?? ""
            return id.count == 11 ? id : nil
        }
        if let pathId = firstCapture(in: path, patterns: ["^/(?:shorts|live|embed|v)/([A-Za-z0-9_-]{11})"]) {
            return pathId
        }
        return comps.queryItems?.first(where: { $0.name == "v" })?.value
    }

    private func findNearTarget(html: String, key: String, targetId: String?) -> String? {
        let pattern = "\"\(NSRegularExpression.escapedPattern(for: key))\"\\s*:\\s*\"(https?:[^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsHtml = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHtml.length))
        guard !matches.isEmpty else { return nil }
        if let targetId = targetId, !targetId.isEmpty {
            for m in matches {
                let start = max(0, m.range.location - 4000)
                let end = min(nsHtml.length, m.range.location + m.range.length + 4000)
                let window = nsHtml.substring(with: NSRange(location: start, length: end - start))
                if window.contains(targetId), m.numberOfRanges > 1 {
                    return nsHtml.substring(with: m.range(at: 1))
                }
            }
        }
        return matches.first.flatMap { $0.numberOfRanges > 1 ? nsHtml.substring(with: $0.range(at: 1)) : nil }
    }

    private func firstCapture(in text: String, patterns: [String]) -> String? {
        let ns = text as NSString
        for p in patterns {
            guard let regex = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { continue }
            if let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 {
                let r = m.range(at: 1)
                if r.location != NSNotFound { return ns.substring(with: r) }
            }
        }
        return nil
    }

    private func extractMetaTag(_ html: String, property: String) -> String? {
        let esc = NSRegularExpression.escapedPattern(for: property)
        return firstCapture(in: html, patterns: [
            "<meta[^>]+(?:property|name)=[\"']\(esc)[\"'][^>]+content=[\"']([^\"']+)[\"']",
            "<meta[^>]+content=[\"']([^\"']+)[\"'][^>]+(?:property|name)=[\"']\(esc)[\"']"
        ])
    }

    private func unescapeJsonUrl(_ raw: String) -> String {
        decodeHtmlEntities(
            raw.replacingOccurrences(of: "\\/", with: "/")
                .replacingOccurrences(of: "\\u0026", with: "&")
                .replacingOccurrences(of: "\\u0025", with: "%")
                .replacingOccurrences(of: "\\u003d", with: "=")
                .replacingOccurrences(of: "\\u003D", with: "=")
        )
    }

    private func decodeHtmlEntities(_ input: String) -> String {
        var result = input
        if let regex = try? NSRegularExpression(pattern: "&#(?:x([0-9a-fA-F]+)|([0-9]+));") {
            let ns = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length)).reversed()
            for m in matches {
                var scalar: UnicodeScalar?
                if m.range(at: 1).location != NSNotFound,
                   let v = UInt32(ns.substring(with: m.range(at: 1)), radix: 16) {
                    scalar = UnicodeScalar(v)
                } else if m.range(at: 2).location != NSNotFound,
                          let v = UInt32(ns.substring(with: m.range(at: 2)), radix: 10) {
                    scalar = UnicodeScalar(v)
                }
                if let sc = scalar, let range = Range(m.range, in: result) {
                    result.replaceSubrange(range, with: String(sc))
                }
            }
        }
        return result
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    private func splitFacebookTitle(_ raw: String) -> (String, String) {
        let parts = raw.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if parts.count >= 3 {
            let author = parts.last ?? "Facebook"
            let caption = parts[1..<(parts.count - 1)].joined(separator: " ")
            return (caption.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression), author)
        }
        if parts.count == 2 { return (parts[0], parts[1]) }
        return (raw, "Facebook")
    }

    private func parseInstagramOgTitle(_ raw: String?) -> (String, String) {
        guard let raw = raw?.replacingOccurrences(of: "\u{200E}", with: "").replacingOccurrences(of: "\u{200F}", with: "").trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return ("", "") }
        if let range = raw.range(of: " on Instagram:", options: .caseInsensitive) {
            let author = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let caption = String(raw[range.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " \"“”"))
            return (caption.isEmpty ? author : caption, author)
        }
        return (raw, "Instagram")
    }

    private func parseContentRangeTotal(_ header: String?) -> Int64? {
        guard let header = header, let slash = header.lastIndex(of: "/") else { return nil }
        return Int64(header[header.index(after: slash)...].trimmingCharacters(in: .whitespaces))
    }

    private func parseMetaEfg(_ streamUrl: String) -> (Int64?, Int?) {
        guard let comps = URLComponents(string: streamUrl),
              let efg = comps.queryItems?.first(where: { $0.name == "efg" })?.value,
              let decodedData = Data(base64Encoded: efg),
              let obj = try? JSONSerialization.jsonObject(with: decodedData) as? [String: Any] else {
            return (nil, nil)
        }
        let dur = (obj["duration_s"] as? NSNumber)?.int64Value
        let tag = (obj["vencode_tag"] as? String) ?? ""
        let height = firstCapture(in: tag, patterns: ["\\.([0-9]{3,4})\\."]).flatMap(Int.init)
        return (dur, height)
    }

    private func inferTwitterHeight(url: String, bitrate: Int64?) -> Int {
        if let regex = try? NSRegularExpression(pattern: "/([0-9]{3,4})x([0-9]{3,4})/"),
           let m = regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)),
           let r1 = Range(m.range(at: 1), in: url),
           let r2 = Range(m.range(at: 2), in: url),
           let w = Int(url[r1]), let h = Int(url[r2]) {
            let shortSide = min(w, h)
            if shortSide >= 1000 { return 1080 }
            if shortSide >= 680 { return 720 }
            if shortSide >= 440 { return 480 }
            return 360
        }
        let br = bitrate ?? 0
        if br >= 2_000_000 { return 1080 }
        if br >= 800_000 { return 720 }
        if br >= 400_000 { return 480 }
        return 360
    }
}

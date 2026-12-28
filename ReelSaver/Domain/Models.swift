import Foundation

enum Platform: String, Codable, CaseIterable, Identifiable {
    case facebook = "FACEBOOK"
    case facebookReels = "FACEBOOK_REELS"
    case tiktok = "TIKTOK"
    case instagram = "INSTAGRAM"
    case twitter = "TWITTER"
    case pinterest = "PINTEREST"
    case youtube = "YOUTUBE"

    var id: String { rawValue }
}

enum ThemeMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }
}

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case arabic = "ar"
    case english = "en"

    var id: String { rawValue }
}

enum PreferredQuality: String, Codable, CaseIterable, Identifiable {
    case best
    case hd1080 = "1080p"
    case hd720 = "720p"
    case sd480 = "480p"

    var id: String { rawValue }
}

struct VideoQualityOption: Identifiable, Hashable, Codable {
    let id: String
    let label: String
    let resolutionHeight: Int
    let downloadUrl: String
    let audioDownloadUrl: String?
    let fileSizeBytes: Int64?
    let isNoWatermark: Bool
    let requiredUserAgent: String?

    init(
        id: String,
        label: String,
        resolutionHeight: Int,
        downloadUrl: String,
        audioDownloadUrl: String? = nil,
        fileSizeBytes: Int64? = nil,
        isNoWatermark: Bool = false,
        requiredUserAgent: String? = nil
    ) {
        self.id = id
        self.label = label
        self.resolutionHeight = resolutionHeight
        self.downloadUrl = downloadUrl
        self.audioDownloadUrl = audioDownloadUrl
        self.fileSizeBytes = fileSizeBytes
        self.isNoWatermark = isNoWatermark
        self.requiredUserAgent = requiredUserAgent
    }
}

struct VideoMetadata: Equatable {
    let sourceUrl: String
    let platform: Platform
    let title: String
    let author: String
    let thumbnailUrl: String?
    let durationSeconds: Int64?
    let qualities: [VideoQualityOption]
}

enum DownloadStatus: String, Codable {
    case queued
    case downloading
    case completed
    case failed
    case cancelled
}

struct DownloadItem: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let author: String
    let platform: Platform
    let sourceUrl: String
    let qualityLabel: String
    let thumbnailUrl: String?
    var localFileName: String
    var savedToPhotos: Bool
    var fileSizeBytes: Int64
    var progress: Double
    var status: DownloadStatus
    var createdAt: Date
}

enum AppError: Error, Equatable {
    case invalidUrl
    case insecureScheme
    case untrustedHost
    case privateVideo
    case rateLimited
    case networkError
    case streamUnavailable
    case storageError
    case photosPermissionDenied
    case unknown
}

enum Formatters {
    static func formatDuration(_ seconds: Int64?) -> String {
        guard let seconds = seconds, seconds > 0 else { return "" }
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    static func formatFileSize(_ bytes: Int64?) -> String {
        guard let bytes = bytes, bytes > 0 else { return "" }
        let d = Double(bytes)
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        if d >= gb { return String(format: "%.2f GB", d / gb) }
        if d >= mb { return String(format: "%.1f MB", d / mb) }
        if d >= kb { return String(format: "%.0f KB", d / kb) }
        return "\(bytes) B"
    }
}

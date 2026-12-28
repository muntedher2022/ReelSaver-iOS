import Foundation

/// Manages concurrent downloads, on-device AVFoundation muxing for HD YouTube,
/// saving to iPhone Photos library, and local history persistence.
@MainActor
final class MediaDownloadManager: ObservableObject {
    @Published private(set) var items: [DownloadItem] = []

    private var activeTasks: [String: Task<Void, Never>] = [:]
    private let historyKey = "reelsaver_ios_downloads_v1"

    init() {
        loadHistory()
    }

    var videosDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("ReelSaverVideos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func localFileURL(for item: DownloadItem) -> URL {
        videosDirectory.appendingPathComponent(item.localFileName)
    }

    func enqueue(
        metadata: VideoMetadata,
        quality: VideoQualityOption,
        onCompleted: @escaping (Result<Void, AppError>) -> Void
    ) {
        guard UrlValidator.isAllowedMediaStreamUrl(quality.downloadUrl) else {
            onCompleted(.failure(.untrustedHost))
            return
        }
        if let audioUrl = quality.audioDownloadUrl, !audioUrl.isEmpty,
           !UrlValidator.isAllowedMediaStreamUrl(audioUrl) {
            onCompleted(.failure(.untrustedHost))
            return
        }

        let id = UUID().uuidString
        let fileName = FilenameSanitizer.sanitizeVideoFileName(metadata.title)
        let uniqueName = "\(String(id.prefix(6)))_\(fileName)"

        let item = DownloadItem(
            id: id,
            title: metadata.title,
            author: metadata.author,
            platform: metadata.platform,
            sourceUrl: metadata.sourceUrl,
            qualityLabel: quality.label,
            thumbnailUrl: metadata.thumbnailUrl,
            localFileName: uniqueName,
            savedToPhotos: false,
            fileSizeBytes: quality.fileSizeBytes ?? 0,
            progress: 0,
            status: .queued,
            createdAt: Date()
        )
        items.insert(item, at: 0)
        saveHistory()

        let destURL = videosDirectory.appendingPathComponent(uniqueName)
        let referer = Self.referer(for: metadata.platform)
        let ua = quality.requiredUserAgent ?? HardenedHttpClient.browserUserAgent

        let task = Task { [weak self] in
            guard let self = self else { return }
            self.updateItem(id: id) { $0.status = .downloading; $0.progress = 0.02 }

            do {
                if let audioUrl = quality.audioDownloadUrl, !audioUrl.isEmpty {
                    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("mux_\(id)", isDirectory: true)
                    try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                    defer { try? FileManager.default.removeItem(at: tempDir) }

                    let videoTmp = tempDir.appendingPathComponent("video.mp4")
                    let audioTmp = tempDir.appendingPathComponent("audio.m4a")

                    try await self.downloadFile(urlString: quality.downloadUrl, referer: referer, userAgent: ua, to: videoTmp) { p in
                        Task { @MainActor in self.updateItem(id: id) { $0.progress = p * 0.70 } }
                    }
                    try Task.checkCancellation()

                    try await self.downloadFile(urlString: audioUrl, referer: referer, userAgent: ua, to: audioTmp) { p in
                        Task { @MainActor in self.updateItem(id: id) { $0.progress = 0.70 + (p * 0.18) } }
                    }
                    try Task.checkCancellation()

                    self.updateItem(id: id) { $0.progress = 0.92 }
                    try await AvFoundationMuxer.mux(videoURL: videoTmp, audioURL: audioTmp, outputURL: destURL)
                } else {
                    try await self.downloadFile(urlString: quality.downloadUrl, referer: referer, userAgent: ua, to: destURL) { p in
                        Task { @MainActor in self.updateItem(id: id) { $0.progress = p * 0.92 } }
                    }
                }

                try Task.checkCancellation()
                let attrs = try? FileManager.default.attributesOfItem(atPath: destURL.path)
                let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0

                var savedPhotos = false
                do {
                    try await PhotoLibrarySaver.saveVideoToPhotos(fileURL: destURL)
                    savedPhotos = true
                } catch let err as AppError where err == .photosPermissionDenied {
                    self.updateItem(id: id) {
                        $0.fileSizeBytes = size
                        $0.progress = 1.0
                        $0.status = .completed
                        $0.savedToPhotos = false
                    }
                    self.activeTasks.removeValue(forKey: id)
                    onCompleted(.failure(.photosPermissionDenied))
                    return
                } catch {
                    savedPhotos = false
                }

                self.updateItem(id: id) {
                    $0.fileSizeBytes = size
                    $0.progress = 1.0
                    $0.status = .completed
                    $0.savedToPhotos = savedPhotos
                }
                self.activeTasks.removeValue(forKey: id)
                onCompleted(.success(()))
            } catch is CancellationError {
                try? FileManager.default.removeItem(at: destURL)
                self.updateItem(id: id) { $0.status = .cancelled }
                self.activeTasks.removeValue(forKey: id)
            } catch let err as AppError {
                try? FileManager.default.removeItem(at: destURL)
                self.updateItem(id: id) { $0.status = .failed }
                self.activeTasks.removeValue(forKey: id)
                onCompleted(.failure(err))
            } catch {
                try? FileManager.default.removeItem(at: destURL)
                self.updateItem(id: id) { $0.status = .failed }
                self.activeTasks.removeValue(forKey: id)
                onCompleted(.failure(.networkError))
            }
        }
        activeTasks[id] = task
    }

    func cancel(id: String) {
        activeTasks[id]?.cancel()
        activeTasks.removeValue(forKey: id)
        updateItem(id: id) { $0.status = .cancelled }
    }

    func delete(_ item: DownloadItem) {
        cancel(id: item.id)
        let url = localFileURL(for: item)
        try? FileManager.default.removeItem(at: url)
        items.removeAll { $0.id == item.id }
        saveHistory()
    }

    func clearCacheAndHistory() {
        for task in activeTasks.values { task.cancel() }
        activeTasks.removeAll()
        items.removeAll()
        saveHistory()
        try? FileManager.default.removeItem(at: videosDirectory)
        HardenedHttpClient.shared.clearInMemoryCookies()
        URLCache.shared.removeAllCachedResponses()
    }

    private func downloadFile(
        urlString: String,
        referer: String,
        userAgent: String,
        to destination: URL,
        onProgress: @escaping (Double) -> Void
    ) async throws {
        guard UrlValidator.isAllowedMediaStreamUrl(urlString),
              let url = URL(string: urlString) else {
            throw AppError.untrustedHost
        }

        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(referer, forHTTPHeaderField: "Referer")
        request.setValue("video/mp4,audio/mp4,application/octet-stream,*/*", forHTTPHeaderField: "Accept")

        let (asyncBytes, response) = try await HardenedHttpClient.shared.downloadSession.bytes(for: request)
        guard let httpResp = response as? HTTPURLResponse else { throw AppError.networkError }
        if httpResp.statusCode == 401 || httpResp.statusCode == 403 || httpResp.statusCode == 404 {
            throw AppError.privateVideo
        }
        if httpResp.statusCode == 429 { throw AppError.rateLimited }
        guard (200...299).contains(httpResp.statusCode) else { throw AppError.networkError }

        let expected = httpResp.expectedContentLength
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }

        var buffer = Data()
        buffer.reserveCapacity(64 * 1024)
        var written: Int64 = 0
        var lastReported = Date.distantPast

        for try await byte in asyncBytes {
            try Task.checkCancellation()
            buffer.append(byte)
            if buffer.count >= 32 * 1024 {
                handle.write(buffer)
                written += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if expected > 0, Date().timeIntervalSince(lastReported) >= 0.25 {
                    lastReported = Date()
                    onProgress(min(1.0, Double(written) / Double(expected)))
                }
            }
        }
        if !buffer.isEmpty {
            handle.write(buffer)
            written += Int64(buffer.count)
        }
        onProgress(1.0)
    }

    private func updateItem(id: String, mutate: (inout DownloadItem) -> Void) {
        if let idx = items.firstIndex(where: { $0.id == id }) {
            mutate(&items[idx])
            saveHistory()
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(Array(items.prefix(100))) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: historyKey),
              let decoded = try? JSONDecoder().decode([DownloadItem].self, from: data) else {
            return
        }
        items = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private static func referer(for platform: Platform) -> String {
        switch platform {
        case .youtube: return "https://www.youtube.com/"
        case .instagram: return "https://www.instagram.com/"
        case .twitter: return "https://x.com/"
        case .pinterest: return "https://www.pinterest.com/"
        case .tiktok: return "https://www.tiktok.com/"
        case .facebook, .facebookReels: return "https://www.facebook.com/"
        }
    }
}

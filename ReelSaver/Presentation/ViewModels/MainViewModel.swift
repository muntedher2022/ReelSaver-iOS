import Combine
import SwiftUI
import UIKit

@MainActor
final class MainViewModel: ObservableObject {
    @Published var urlInput: String = ""
    @Published var detectedPlatform: Platform? = nil
    @Published var clipboardSuggestedUrl: String? = nil
    @Published var isFetchingMetadata: Bool = false
    @Published var videoMetadata: VideoMetadata? = nil
    @Published var selectedQuality: VideoQualityOption? = nil
    @Published var error: AppError? = nil
    @Published var toastMessage: String? = nil
    @Published var playingItem: DownloadItem? = nil

    @Published var themeMode: ThemeMode {
        didSet { UserDefaults.standard.set(themeMode.rawValue, forKey: "pref_theme") }
    }
    @Published var preferredQuality: PreferredQuality {
        didSet { UserDefaults.standard.set(preferredQuality.rawValue, forKey: "pref_quality") }
    }
    @Published var appLanguage: AppLanguage {
        didSet { UserDefaults.standard.set(appLanguage.rawValue, forKey: "pref_language") }
    }

    let downloadManager = MediaDownloadManager()
    private let resolver = MediaResolverService()
    private var lastDismissedClipboardUrl: String?
    private var cancellables = Set<AnyCancellable>()

    var l10n: L10n { L10n(language: appLanguage) }

    init() {
        self.themeMode = ThemeMode(rawValue: UserDefaults.standard.string(forKey: "pref_theme") ?? "") ?? .system
        self.preferredQuality = PreferredQuality(rawValue: UserDefaults.standard.string(forKey: "pref_quality") ?? "") ?? .best
        self.appLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "pref_language") ?? "") ?? .system

        downloadManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    func onUrlChanged(_ newValue: String) {
        urlInput = newValue
        detectedPlatform = UrlValidator.detectPlatformOrNull(newValue)
        error = nil
        if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            videoMetadata = nil
            selectedQuality = nil
        }
    }

    func clearUrl() {
        urlInput = ""
        detectedPlatform = nil
        videoMetadata = nil
        selectedQuality = nil
        error = nil
    }

    func pasteFromClipboard() {
        if let str = UIPasteboard.general.string {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                onUrlChanged(trimmed)
            }
        }
    }

    func inspectClipboard() {
        guard UIPasteboard.general.hasStrings || UIPasteboard.general.hasURLs else {
            clipboardSuggestedUrl = nil
            return
        }
        let raw = UIPasteboard.general.string
        if let extracted = UrlValidator.extractFirstSupportedUrl(from: raw),
           extracted != urlInput.trimmingCharacters(in: .whitespacesAndNewlines),
           extracted != lastDismissedClipboardUrl {
            clipboardSuggestedUrl = extracted
        } else {
            clipboardSuggestedUrl = nil
        }
    }

    func acceptClipboardSuggestion() {
        guard let suggested = clipboardSuggestedUrl else { return }
        clipboardSuggestedUrl = nil
        onUrlChanged(suggested)
        Task { await fetchMetadata() }
    }

    func dismissClipboardSuggestion() {
        lastDismissedClipboardUrl = clipboardSuggestedUrl
        clipboardSuggestedUrl = nil
    }

    func fetchMetadata() async {
        let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if case let .invalid(err) = UrlValidator.validateInputUrl(trimmed) {
            error = err
            videoMetadata = nil
            selectedQuality = nil
            return
        }

        isFetchingMetadata = true
        error = nil
        videoMetadata = nil
        selectedQuality = nil

        let result = await resolver.resolve(rawUrl: trimmed)
        isFetchingMetadata = false

        switch result {
        case .success(let meta):
            detectedPlatform = meta.platform
            videoMetadata = meta
            selectedQuality = pickPreferredQuality(meta.qualities)
            error = nil
        case .failure(let err):
            videoMetadata = nil
            selectedQuality = nil
            error = err
        }
    }

    func startDownload() {
        guard let meta = videoMetadata,
              let quality = selectedQuality ?? meta.qualities.first else { return }

        showToast(l10n.downloadStartedBanner)
        downloadManager.enqueue(metadata: meta, quality: quality) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success:
                self.showToast(self.l10n.savedToPhotosBanner)
            case .failure(let err):
                self.error = err
                self.showToast(self.l10n.errorMessage(err))
            }
        }
    }

    func clearCacheAndHistory() {
        downloadManager.clearCacheAndHistory()
        showToast(l10n.cacheClearedBanner)
    }

    func toggleThemeQuick(isCurrentlyDark: Bool) {
        themeMode = isCurrentlyDark ? .light : .dark
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }

    private func pickPreferredQuality(_ options: [VideoQualityOption]) -> VideoQualityOption? {
        guard !options.isEmpty else { return nil }
        switch preferredQuality {
        case .best:
            return options.max { $0.resolutionHeight < $1.resolutionHeight }
        case .hd1080:
            return options.filter { $0.resolutionHeight <= 1080 }.max { $0.resolutionHeight < $1.resolutionHeight } ?? options.first
        case .hd720:
            return options.filter { $0.resolutionHeight <= 720 }.max { $0.resolutionHeight < $1.resolutionHeight } ?? options.first
        case .sd480:
            return options.filter { $0.resolutionHeight <= 480 }.max { $0.resolutionHeight < $1.resolutionHeight } ?? options.last
        }
    }
}

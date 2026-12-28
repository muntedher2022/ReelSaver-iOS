import SwiftUI

struct DownloadsView: View {
    @ObservedObject var viewModel: MainViewModel
    let palette: AppPalette
    let l10n: L10n

    private var activeItems: [DownloadItem] {
        viewModel.downloadManager.items.filter { $0.status == .queued || $0.status == .downloading }
    }

    private var savedItems: [DownloadItem] {
        viewModel.downloadManager.items.filter { $0.status != .queued && $0.status != .downloading }
    }

    var body: some View {
        Group {
            if viewModel.downloadManager.items.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !activeItems.isEmpty {
                            Text(l10n.activeDownloadsSection)
                                .font(.headline)
                                .foregroundColor(palette.textPrimary)
                            ForEach(activeItems) { item in
                                activeCard(item)
                            }
                        }

                        if !savedItems.isEmpty {
                            Text(l10n.savedVideosSection)
                                .font(.headline)
                                .foregroundColor(palette.textPrimary)
                                .padding(.top, activeItems.isEmpty ? 0 : 8)
                            ForEach(savedItems) { item in
                                savedCard(item)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
    }

    private func activeCard(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(1)
                    Text(item.status == .queued ? l10n.statusQueued : l10n.statusDownloading(Int(item.progress * 100)))
                        .font(.caption)
                        .foregroundColor(palette.primary)
                }
                Spacer()
                Button {
                    viewModel.downloadManager.cancel(id: item.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundColor(palette.error)
                }
                .buttonStyle(.plain)
            }

            ProgressView(value: item.progress)
                .tint(palette.primary)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(palette.primary.opacity(0.45), lineWidth: 1))
    }

    private func savedCard(_ item: DownloadItem) -> some View {
        let fileURL = viewModel.downloadManager.localFileURL(for: item)
        let fileExists = item.status == .completed && FileManager.default.fileExists(atPath: fileURL.path)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    if let thumb = item.thumbnailUrl, let url = URL(string: thumb) {
                        AsyncImage(url: url) { phase in
                            if case .success(let img) = phase {
                                img.resizable().aspectRatio(contentMode: .fill)
                            } else {
                                thumbFallback
                            }
                        }
                    } else {
                        thumbFallback
                    }
                }
                .frame(width: 92, height: 66)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(2)

                    HStack(spacing: 8) {
                        PlatformBadgeView(platform: item.platform, palette: palette, l10n: l10n)
                        let sizeStr = Formatters.formatFileSize(item.fileSizeBytes)
                        Text(sizeStr.isEmpty ? item.qualityLabel : "\(item.qualityLabel) • \(sizeStr)")
                            .font(.caption2)
                            .foregroundColor(palette.textSecondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 4) {
                        let (icon, color, label) = statusPresentation(for: item.status)
                        Image(systemName: icon)
                            .font(.caption2)
                            .foregroundColor(color)
                        Text(label)
                            .font(.caption2.weight(.medium))
                            .foregroundColor(color)
                    }
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                if fileExists {
                    Button {
                        viewModel.playingItem = item
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text(l10n.actionPlay)
                        }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .foregroundColor(palette.onPrimaryContainer)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.primaryContainer))
                    }
                    .buttonStyle(.plain)

                    ShareLink(item: fileURL) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                            Text(l10n.actionShare)
                        }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .foregroundColor(palette.textPrimary)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.surfaceVariant))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    viewModel.downloadManager.delete(item)
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline)
                        .foregroundColor(palette.error)
                        .frame(width: 38, height: 38)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.errorContainer.opacity(0.6)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private func statusPresentation(for status: DownloadStatus) -> (String, Color, String) {
        switch status {
        case .completed: return ("checkmark.circle.fill", palette.success, l10n.statusCompleted)
        case .cancelled: return ("xmark.circle.fill", palette.textSecondary, l10n.statusCancelled)
        default: return ("exclamationmark.circle.fill", palette.error, l10n.statusFailed)
        }
    }

    private var thumbFallback: some View {
        ZStack {
            palette.surfaceVariant
            Image(systemName: "film")
                .foregroundColor(palette.textSecondary)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 56))
                .foregroundColor(palette.primary.opacity(0.65))
            Text(l10n.downloadsEmptyTitle)
                .font(.title3.weight(.semibold))
                .foregroundColor(palette.textPrimary)
                .multilineTextAlignment(.center)
            Text(l10n.downloadsEmptySubtitle)
                .font(.subheadline)
                .foregroundColor(palette.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

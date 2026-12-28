import SwiftUI

struct VideoPreviewCardView: View {
    let metadata: VideoMetadata
    let selectedQuality: VideoQualityOption?
    let palette: AppPalette
    let l10n: L10n
    let onSelectQuality: (VideoQualityOption) -> Void
    let onDownload: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack {
                if let thumbStr = metadata.thumbnailUrl, let url = URL(string: thumbStr) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        default:
                            placeholderThumb
                        }
                    }
                } else {
                    placeholderThumb
                }
            }
            .frame(height: 196)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .topLeading) {
                PlatformBadgeView(platform: metadata.platform, palette: palette, l10n: l10n, onImageOverlay: true)
                    .padding(10)
            }
            .overlay(alignment: .bottomTrailing) {
                let dur = Formatters.formatDuration(metadata.durationSeconds)
                if !dur.isEmpty {
                    Text(dur)
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.72)))
                        .padding(10)
                }
            }

            Text(metadata.title)
                .font(.headline)
                .foregroundColor(palette.textPrimary)
                .lineLimit(2)

            HStack(spacing: 6) {
                Image(systemName: "person.circle.fill")
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
                Text(metadata.author)
                    .font(.caption)
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(l10n.selectQuality)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(palette.textPrimary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(metadata.qualities) { option in
                            let isSelected = selectedQuality?.id == option.id
                            let sizeText = Formatters.formatFileSize(option.fileSizeBytes)
                            let label = sizeText.isEmpty ? option.label : "\(option.label) • \(sizeText)"

                            Button {
                                onSelectQuality(option)
                            } label: {
                                HStack(spacing: 5) {
                                    Text(label)
                                        .font(.caption.weight(.semibold))
                                    if option.isNoWatermark {
                                        Image(systemName: "checkmark.seal.fill")
                                            .font(.caption2)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .foregroundColor(isSelected ? palette.onPrimaryContainer : palette.textPrimary)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(isSelected ? palette.primaryContainer : palette.surfaceVariant)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(isSelected ? palette.primary : palette.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Button(action: onDownload) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.body.weight(.semibold))
                    Text(l10n.actionDownload)
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .foregroundColor(palette.onPrimary)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.primary))
            }
            .buttonStyle(.plain)
            .disabled(selectedQuality == nil)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private var placeholderThumb: some View {
        ZStack {
            palette.surfaceVariant
            Image(systemName: "play.circle")
                .font(.system(size: 46))
                .foregroundColor(palette.textSecondary)
        }
    }
}

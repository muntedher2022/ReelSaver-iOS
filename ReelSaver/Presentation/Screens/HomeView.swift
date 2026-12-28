import SwiftUI

struct HomeView: View {
    @ObservedObject var viewModel: MainViewModel
    let palette: AppPalette
    let l10n: L10n

    @FocusState private var isUrlFieldFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Clipboard auto-detect banner
                if let suggested = viewModel.clipboardSuggestedUrl {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .foregroundColor(palette.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n.clipboardDetectedTitle)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(palette.onSecondaryContainer)
                            Text(suggested)
                                .font(.caption2)
                                .foregroundColor(palette.onSecondaryContainer.opacity(0.8))
                                .lineLimit(1)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                        Spacer(minLength: 4)
                        Button {
                            isUrlFieldFocused = false
                            viewModel.acceptClipboardSuggestion()
                        } label: {
                            Text(l10n.clipboardPasteChip)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(palette.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.surface))
                        }
                        .buttonStyle(.plain)

                        Button {
                            viewModel.dismissClipboardSuggestion()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundColor(palette.onSecondaryContainer)
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.secondaryContainer.opacity(0.75)))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.secondary.opacity(0.35), lineWidth: 1))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Hero Header
                VStack(alignment: .leading, spacing: 6) {
                    Text(l10n.homeHeadline)
                        .font(.title2.weight(.bold))
                        .foregroundColor(palette.textPrimary)
                    Text(l10n.homeSubtitle)
                        .font(.subheadline)
                        .foregroundColor(palette.textSecondary)
                }

                // Smart URL Input Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(l10n.urlInputLabel)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(palette.textPrimary)
                        Spacer()
                        if let platform = viewModel.detectedPlatform {
                            PlatformBadgeView(platform: platform, palette: palette, l10n: l10n)
                                .transition(.opacity)
                        }
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "link")
                            .foregroundColor(palette.primary)

                        TextField(
                            l10n.urlInputPlaceholder,
                            text: Binding(
                                get: { viewModel.urlInput },
                                set: { viewModel.onUrlChanged($0) }
                            )
                        )
                        .focused($isUrlFieldFocused)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .submitLabel(.go)
                        .onSubmit {
                            isUrlFieldFocused = false
                            Task { await viewModel.fetchMetadata() }
                        }
                        .foregroundColor(palette.textPrimary)
                        .environment(\.layoutDirection, .leftToRight)

                        if !viewModel.urlInput.isEmpty {
                            Button {
                                viewModel.clearUrl()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(palette.textSecondary)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                viewModel.pasteFromClipboard()
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                                    .foregroundColor(palette.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.background))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(isUrlFieldFocused ? palette.primary : palette.border, lineWidth: isUrlFieldFocused ? 1.5 : 1)
                    )

                    Button {
                        isUrlFieldFocused = false
                        Task { await viewModel.fetchMetadata() }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.body.weight(.semibold))
                            Text(l10n.actionFetch)
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .foregroundColor(palette.onPrimary)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(viewModel.urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isFetchingMetadata
                                      ? palette.primary.opacity(0.45)
                                      : palette.primary)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isFetchingMetadata)

                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.caption)
                            .foregroundColor(palette.secondary)
                        Text(l10n.supportedPlatformsHint)
                            .font(.caption)
                            .foregroundColor(palette.textSecondary)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(palette.border, lineWidth: 1))

                // Error Banner
                if let error = viewModel.error {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundColor(palette.error)
                            .font(.title3)
                        Text(l10n.errorMessage(error))
                            .font(.subheadline)
                            .foregroundColor(palette.onErrorContainer)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.errorContainer))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.error.opacity(0.35), lineWidth: 1))
                }

                // Shimmer Loading Placeholder
                if viewModel.isFetchingMetadata {
                    ShimmerCardView(palette: palette)
                }

                // Video Preview Card
                if let meta = viewModel.videoMetadata, !viewModel.isFetchingMetadata {
                    VideoPreviewCardView(
                        metadata: meta,
                        selectedQuality: viewModel.selectedQuality,
                        palette: palette,
                        l10n: l10n,
                        onSelectQuality: { viewModel.selectedQuality = $0 },
                        onDownload: { viewModel.startDownload() }
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(palette.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .animation(.easeInOut(duration: 0.22), value: viewModel.isFetchingMetadata)
        .animation(.easeInOut(duration: 0.22), value: viewModel.videoMetadata != nil)
        .animation(.easeInOut(duration: 0.22), value: viewModel.clipboardSuggestedUrl != nil)
    }
}

import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: MainViewModel
    let palette: AppPalette
    let l10n: L10n

    @Environment(\.openURL) private var openURL

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.1"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Appearance
                sectionCard(icon: "paintbrush.fill", title: l10n.settingsAppearance) {
                    HStack(spacing: 8) {
                        chip(l10n.themeSystem, icon: "circle.lefthalf.filled", selected: viewModel.themeMode == .system) {
                            viewModel.themeMode = .system
                        }
                        chip(l10n.themeLight, icon: "sun.max.fill", selected: viewModel.themeMode == .light) {
                            viewModel.themeMode = .light
                        }
                        chip(l10n.themeDark, icon: "moon.fill", selected: viewModel.themeMode == .dark) {
                            viewModel.themeMode = .dark
                        }
                    }
                }

                // Language
                sectionCard(icon: "globe", title: l10n.settingsLanguage) {
                    HStack(spacing: 8) {
                        chip(l10n.langSystem, icon: nil, selected: viewModel.appLanguage == .system) {
                            viewModel.appLanguage = .system
                        }
                        chip(l10n.langArabic, icon: nil, selected: viewModel.appLanguage == .arabic) {
                            viewModel.appLanguage = .arabic
                        }
                        chip(l10n.langEnglish, icon: nil, selected: viewModel.appLanguage == .english) {
                            viewModel.appLanguage = .english
                        }
                    }
                }

                // Default Quality
                sectionCard(icon: "sparkles.tv", title: l10n.settingsDefaultQuality) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip(l10n.qualityBest, icon: nil, selected: viewModel.preferredQuality == .best) {
                                viewModel.preferredQuality = .best
                            }
                            chip(l10n.quality1080, icon: nil, selected: viewModel.preferredQuality == .hd1080) {
                                viewModel.preferredQuality = .hd1080
                            }
                            chip(l10n.quality720, icon: nil, selected: viewModel.preferredQuality == .hd720) {
                                viewModel.preferredQuality = .hd720
                            }
                            chip(l10n.quality480, icon: nil, selected: viewModel.preferredQuality == .sd480) {
                                viewModel.preferredQuality = .sd480
                            }
                        }
                    }
                }

                // Storage & Cache
                sectionCard(icon: "trash.slash.fill", title: l10n.settingsStorage) {
                    Text(l10n.clearCacheSubtitle)
                        .font(.caption)
                        .foregroundColor(palette.textSecondary)

                    Button {
                        viewModel.clearCacheAndHistory()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "trash")
                            Text(l10n.clearCacheHistory)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(palette.error)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.errorContainer.opacity(0.45)))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.error.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                // Security
                sectionCard(icon: "checkmark.shield.fill", title: l10n.securityTitle) {
                    Text(l10n.securityBody)
                        .font(.caption)
                        .foregroundColor(palette.textSecondary)
                }

                // About the App (Developer: منتظر القطراني)
                sectionCard(icon: "info.circle.fill", title: l10n.aboutTitle) {
                    HStack {
                        Text(l10n.appName)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(palette.textPrimary)
                        Spacer()
                        Text(l10n.aboutVersion(appVersion))
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(palette.onPrimaryContainer)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.primaryContainer))
                    }

                    Text(l10n.aboutDescription)
                        .font(.caption)
                        .foregroundColor(palette.textSecondary)

                    Divider().overlay(palette.border)

                    HStack(spacing: 10) {
                        Image(systemName: "person.fill")
                            .foregroundColor(palette.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n.aboutDeveloperLabel)
                                .font(.caption2)
                                .foregroundColor(palette.textSecondary)
                            Text(l10n.aboutDeveloperName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(palette.textPrimary)
                        }
                    }

                    Button {
                        if let mailUrl = URL(string: "mailto:\(l10n.aboutEmailValue)") {
                            openURL(mailUrl)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "envelope.fill")
                                .foregroundColor(palette.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l10n.aboutEmailLabel)
                                    .font(.caption2)
                                    .foregroundColor(palette.textSecondary)
                                Text(l10n.aboutEmailValue)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(palette.primary)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surfaceVariant.opacity(0.65)))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(palette.background.ignoresSafeArea())
    }

    private func sectionCard<Content: View>(
        icon: String,
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundColor(palette.primary)
                Text(title)
                    .font(.headline)
                    .foregroundColor(palette.textPrimary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private func chip(_ label: String, icon: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon = icon {
                    Image(systemName: icon).font(.caption2)
                }
                Text(label).font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundColor(selected ? palette.onPrimaryContainer : palette.textPrimary)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? palette.primaryContainer : palette.surfaceVariant))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? palette.primary : palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

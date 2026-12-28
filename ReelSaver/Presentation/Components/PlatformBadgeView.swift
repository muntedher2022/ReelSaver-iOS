import SwiftUI

struct PlatformBadgeView: View {
    let platform: Platform
    let palette: AppPalette
    let l10n: L10n
    var onImageOverlay: Bool = false

    var body: some View {
        let accent = palette.platformAccent(platform)
        HStack(spacing: 5) {
            Image(systemName: palette.platformSystemImage(platform))
                .font(.system(size: 12, weight: .semibold))
            Text(l10n.platformLabel(platform))
                .font(.caption.weight(.semibold))
        }
        .foregroundColor(accent)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(onImageOverlay ? palette.surface.opacity(0.92) : accent.opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(accent.opacity(onImageOverlay ? 0.55 : 0.35), lineWidth: 1)
        )
    }
}

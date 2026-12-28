import SwiftUI

struct ShimmerCardView: View {
    let palette: AppPalette
    @State private var phase: CGFloat = -0.5

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            shimmerRect(height: 185, radius: 16)
            shimmerRect(height: 20, radius: 8)
                .frame(maxWidth: 240)
            shimmerRect(height: 14, radius: 7)
                .frame(maxWidth: 140)
            HStack(spacing: 8) {
                shimmerRect(height: 34, radius: 12).frame(width: 86)
                shimmerRect(height: 34, radius: 12).frame(width: 86)
                shimmerRect(height: 34, radius: 12).frame(width: 86)
            }
            shimmerRect(height: 50, radius: 16)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(palette.border, lineWidth: 1))
        .onAppear {
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                phase = 1.5
            }
        }
    }

    private func shimmerRect(height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [palette.surfaceVariant, palette.surface, palette.surfaceVariant],
                    startPoint: UnitPoint(x: phase - 0.5, y: 0),
                    endPoint: UnitPoint(x: phase, y: 1)
                )
            )
            .frame(height: height)
    }
}

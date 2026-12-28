import SwiftUI

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

struct AppPalette {
    let isDark: Bool

    var background: Color { isDark ? Color(hex: 0x0B1120) : Color(hex: 0xF7F9FC) }
    var surface: Color { isDark ? Color(hex: 0x162032) : Color(hex: 0xFFFFFF) }
    var surfaceVariant: Color { isDark ? Color(hex: 0x1E2B42) : Color(hex: 0xEEF2F7) }
    var border: Color { isDark ? Color(hex: 0x24324A) : Color(hex: 0xE2E8F0) }
    var primary: Color { isDark ? Color(hex: 0x818CF8) : Color(hex: 0x4F46E5) }
    var onPrimary: Color { isDark ? Color(hex: 0x1E1B4B) : Color.white }
    var primaryContainer: Color { isDark ? Color(hex: 0x312E81) : Color(hex: 0xE0E7FF) }
    var onPrimaryContainer: Color { isDark ? Color(hex: 0xE0E7FF) : Color(hex: 0x1E1B4B) }
    var secondary: Color { isDark ? Color(hex: 0x38BDF8) : Color(hex: 0x0EA5E9) }
    var secondaryContainer: Color { isDark ? Color(hex: 0x0C4A6E) : Color(hex: 0xE0F2FE) }
    var onSecondaryContainer: Color { isDark ? Color(hex: 0xE0F2FE) : Color(hex: 0x0C4A6E) }
    var textPrimary: Color { isDark ? Color(hex: 0xF1F5F9) : Color(hex: 0x0F172A) }
    var textSecondary: Color { isDark ? Color(hex: 0x94A3B8) : Color(hex: 0x475569) }
    var error: Color { isDark ? Color(hex: 0xF87171) : Color(hex: 0xDC2626) }
    var errorContainer: Color { isDark ? Color(hex: 0x450A0A) : Color(hex: 0xFEE2E2) }
    var onErrorContainer: Color { isDark ? Color(hex: 0xFECACA) : Color(hex: 0x7F1D1D) }
    var success: Color { Color(hex: 0x10B981) }

    func platformAccent(_ platform: Platform) -> Color {
        switch platform {
        case .facebook: return Color(hex: 0x1877F2)
        case .facebookReels: return Color(hex: 0xE1306C)
        case .tiktok: return Color(hex: 0x00B8D4)
        case .instagram: return Color(hex: 0xD62976)
        case .twitter: return Color(hex: 0x0EA5E9)
        case .pinterest: return Color(hex: 0xE60023)
        case .youtube: return Color(hex: 0xEF4444)
        }
    }

    func platformSystemImage(_ platform: Platform) -> String {
        switch platform {
        case .facebook: return "play.rectangle.fill"
        case .facebookReels: return "film.fill"
        case .tiktok: return "music.note"
        case .instagram: return "camera.fill"
        case .twitter: return "at"
        case .pinterest: return "pin.fill"
        case .youtube: return "play.tv.fill"
        }
    }
}

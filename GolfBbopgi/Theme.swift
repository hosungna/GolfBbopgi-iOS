import SwiftUI

extension Color {
    /// 0xRRGGBB hex color.
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

/// Masters Emerald & Brushed Gold palette — mirrors the Android v1.0.5 colors.
enum Palette {
    static let emerald = Color(hex: 0x0B4D31)
    static let emeraldLight = Color(hex: 0x17724B)
    static let emeraldDeep = Color(hex: 0x052A1A)
    static let gold = Color(hex: 0xD8B86A)
    static let goldLight = Color(hex: 0xF4E3B2)
    static let goldDark = Color(hex: 0xA8823C)
    static let paperBg = Color(hex: 0xF3F0E7)
    static let cardWhite = Color(hex: 0xFFFFFF)
    static let ink = Color(hex: 0x1E2A24)
    static let muted = Color(hex: 0x6B7168)
    static let borderSoft = Color(hex: 0xDDD7C6)
    static let highlightBg = Color(hex: 0xFFF8E6)
    static let onGold = Color(hex: 0x231A00)
    static let pillDark = Color(hex: 0x2A2A2A)

    // Stick colors
    static let redStick = Color(hex: 0xC63D2F)
    static let greenStick = Color(hex: 0x1E8449)
    static let jokerDark = Color(hex: 0x1C1C1C)

    // Mystery stick (face-down) wood colors
    static let woodLight = Color(hex: 0xE3B373)
    static let woodMid = Color(hex: 0xA46E3B)
    static let woodDark = Color(hex: 0x5B3A1D)
}

/// Cup artwork palette (Masters Emerald & Gold) — mirrors DrawCupAnimation.kt.
enum CupPalette {
    static let red = Color(hex: 0xC83E37)
    static let green = Color(hex: 0x2E9A59)
    static let joker = Color(hex: 0x1C1C1E)
    static let gold = Color(hex: 0xD8B86A)
    static let goldLight = Color(hex: 0xF4E3B2)
    static let goldDark = Color(hex: 0xA8823C)
    static let emerald = Color(hex: 0x0B4D31)
    static let emeraldDeep = Color(hex: 0x052A1A)
    static let woodLight = Color(hex: 0xE3B373)
    static let woodMid = Color(hex: 0xA46E3B)
    static let woodDark = Color(hex: 0x5B3A1D)
    static let woodDeep = Color(hex: 0x3A2310)
    static let mouthDark = Color(hex: 0x2A190C)
}

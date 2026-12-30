import SwiftUI
import UIKit

public enum TakalColors {
    // MARK: - Brand Palette (Filipino Ingredients)
    public static let malunggay = Color(hex: 0x315C45)
    public static let pandan = Color(hex: 0xA8BD98)
    public static let rice = Color(hex: 0xF7F4EB)
    public static let turmeric = Color(hex: 0xD9A441)
    public static let deepTurmeric = Color(hex: 0x7D570B)
    public static let charcoal = Color(hex: 0x252C27)

    // MARK: - Adaptive Semantic Tokens
    public static let canvas = Color.adaptive(lightHex: 0xF7F4EB, darkHex: 0x181D1A)
    public static let surface = Color.adaptive(lightHex: 0xFFFFFF, darkHex: 0x232A26)
    public static let surfaceSecondary = Color.adaptive(lightHex: 0xEFECE1, darkHex: 0x2C3530)
    public static let borderSubtle = Color.adaptive(lightHex: 0xE2DDD0, darkHex: 0x343F39)

    public static let inkPrimary = Color.adaptive(lightHex: 0x252C27, darkHex: 0xF7F4EB)
    public static let inkSecondary = Color.adaptive(lightHex: 0x525C55, darkHex: 0xB5C0B8)

    public static let accentPrimary = Color.adaptive(lightHex: 0x315C45, darkHex: 0xA8BD98)
    public static let accentOnPrimary = Color.adaptive(lightHex: 0xF7F4EB, darkHex: 0x181D1A)
    public static let accentSecondary = Color.adaptive(lightHex: 0xA8BD98, darkHex: 0x315C45)

    public static let accentWarm = Color(hex: 0xD9A441)
    public static let accentWarmText = Color.adaptive(lightHex: 0x7D570B, darkHex: 0xD9A441)
    public static let accentWarmForeground = Color(hex: 0x252C27)

    public static let statusSuccess = Color.adaptive(lightHex: 0x2E6B47, darkHex: 0x8FBF9E)
    public static let statusWarning = Color.adaptive(lightHex: 0x7D570B, darkHex: 0xE3B75E)
    public static let statusCaution = Color.adaptive(lightHex: 0xA63D2F, darkHex: 0xE88B7D)
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    static func adaptive(lightHex: UInt32, darkHex: UInt32) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? darkHex : lightHex
            let red = CGFloat((hex >> 16) & 0xFF) / 255.0
            let green = CGFloat((hex >> 8) & 0xFF) / 255.0
            let blue = CGFloat(hex & 0xFF) / 255.0
            return UIColor(red: red, green: green, blue: blue, alpha: 1.0)
        })
    }
}

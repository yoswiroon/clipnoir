import AppKit
import SwiftUI

enum ClipnoirPalette {
    // The neutral ramp in DESIGN.md. Roles share these values across appearances.
    fileprivate enum Neutral: UInt32 {
        case neutral0 = 0xFFFFFF
        case neutral1 = 0xF3F5F8
        case neutral2 = 0xE4E9EF
        case neutral3 = 0xD5DCE5
        case neutral4 = 0xA9B3BF
        case neutral5 = 0x7C8794
        case neutral6 = 0x5F6B78
        case neutral7 = 0x454E59
        case neutral8 = 0x30363E
        case neutral9 = 0x1C1E22
        case neutral10 = 0x101114

        private var rgb: (red: Double, green: Double, blue: Double) {
            (Double(rawValue >> 16) / 255, Double((rawValue >> 8) & 255) / 255, Double(rawValue & 255) / 255)
        }

        var nsColor: NSColor {
            // Frost blends with AppKit's white in light appearance.
            if self == .neutral0 { return .white }
            let (red, green, blue) = rgb
            return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        }

        var color: Color {
            let (red, green, blue) = rgb
            return Color(red: red, green: green, blue: blue)
        }
    }

    struct Token: Sendable {
        private let light: Neutral
        private let dark: Neutral

        fileprivate init(_ light: Neutral, _ dark: Neutral? = nil) {
            self.light = light
            self.dark = dark ?? light
        }

        func color(in scheme: ColorScheme) -> Color {
            (scheme == .dark ? dark : light).color
        }

        func nsColor(in scheme: ColorScheme) -> NSColor {
            (scheme == .dark ? dark : light).nsColor
        }

        var nsColor: NSColor {
            if light == dark { return light.nsColor }
            return NSColor(name: nil) { appearance in
                let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return nsColor(in: dark ? .dark : .light)
            }
        }
    }

    static let paper = Token(.neutral0, .neutral9)
    static let base = Token(.neutral1, .neutral8)
    static let ink = Token(.neutral9, .neutral1)
    static let muted = Token(.neutral7, .neutral3)
    static let line = Token(.neutral3, .neutral6)
    static let switchOff = Token(.neutral5)
    static let neutral10 = Token(.neutral10)

    static let veilTint = Token(.neutral0, .neutral8)
    static let veilOpacity = 0.48
    static let veilOnSelection = Color.black.opacity(0.18)

    static func frostEdge(in scheme: ColorScheme, selected: Bool) -> Color {
        let opacity = selected ? 0.22 : (scheme == .dark ? 0.12 : 0.55)
        return .white.opacity(opacity)
    }
}

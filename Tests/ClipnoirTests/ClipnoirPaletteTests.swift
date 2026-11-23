import AppKit
import SwiftUI
import Testing
@testable import Clipnoir

@Test(arguments: [ColorScheme.light, .dark])
@MainActor func paletteTokensKeepTheirSRGBValues(in scheme: ColorScheme) throws {
    let dark = scheme == .dark
    let appearanceNames: [NSAppearance.Name] = dark
        ? [.darkAqua, .accessibilityHighContrastDarkAqua]
        : [.aqua, .accessibilityHighContrastAqua]
    let appearances = try appearanceNames.map { name in try #require(NSAppearance(named: name)) }
    let tokens: [(token: ClipnoirPalette.Token, light: UInt32, dark: UInt32)] = [
        (ClipnoirPalette.paper, 0xFFFFFF, 0x1C1E22),
        (ClipnoirPalette.base, 0xF3F5F8, 0x30363E),
        (ClipnoirPalette.ink, 0x1C1E22, 0xF3F5F8),
        (ClipnoirPalette.muted, 0x454E59, 0xD5DCE5),
        (ClipnoirPalette.line, 0xD5DCE5, 0x5F6B78),
        (ClipnoirPalette.switchOff, 0x7C8794, 0x7C8794),
        (ClipnoirPalette.neutral10, 0x101114, 0x101114),
        (ClipnoirPalette.veilTint, 0xFFFFFF, 0x30363E),
    ]

    func channels(_ color: NSColor?) throws -> [Double] {
        let color = try #require(color)
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
    }

    func expectChannels(_ actual: [Double], _ expected: [Double]) {
        for (value, reference) in zip(actual, expected) {
            #expect(abs(value - reference) < 0.000_01)
        }
    }

    for (token, light, darkValue) in tokens {
        let hex = dark ? darkValue : light
        let expected = [Double(hex >> 16) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255, 1]
        let swiftUI = token.color(in: scheme).resolve(in: EnvironmentValues())
        expectChannels([Double(swiftUI.red), Double(swiftUI.green), Double(swiftUI.blue), Double(swiftUI.opacity)], expected)

        let appKit = token.nsColor(in: scheme).usingColorSpace(.sRGB)
        expectChannels(try channels(appKit), expected)
        let dynamic = token.nsColor
        for appearance in appearances {
            var resolved: NSColor?
            appearance.performAsCurrentDrawingAppearance {
                resolved = dynamic.usingColorSpace(.sRGB)
            }
            expectChannels(try channels(resolved), expected)
        }
    }
}

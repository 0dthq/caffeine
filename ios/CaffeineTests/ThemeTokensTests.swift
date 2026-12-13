import SwiftUI
import XCTest
import UIKit
@testable import Caffeine

/// ios/Design/tokens.json is Caffeine's hand-authored palette, and ThemeTokens.swift is generated from it. These fail when the two drift
/// (someone edited one by hand, or regenerated only one).
final class ThemeTokensTests: XCTestCase {
    private struct Doc: Decodable {
        struct C: Decodable { let hex: String; let alpha: Double }
        struct P: Decodable { let dark: C?; let light: C?; let both: C? }
        struct S: Decodable { let value: Value }
        let roles: [String: P]
        let literals: [String: P]
        let scalars: [String: S]
    }

    private enum Value: Decodable {
        case number(Double), text(String)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let n = try? c.decode(Double.self) { self = .number(n) } else { self = .text(try c.decode(String.self)) }
        }
    }

    private func doc() throws -> Doc {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "tokens", withExtension: "json"), "tokens.json is not in the test bundle")
        return try JSONDecoder().decode(Doc.self, from: Data(contentsOf: url))
    }

    private func check(_ group: String, _ json: [String: Doc.P], _ swift: [String: ThemeTokens.Pair]) {
        XCTAssertEqual(Set(json.keys), Set(swift.keys), "\(group): the names differ; run ios/design/generate_theme.py")
        for (name, p) in json {
            guard let s = swift[name] else { continue }
            let dark = p.dark ?? p.both!, light = p.light ?? p.both!
            XCTAssertEqual(s.dark.hex, UInt32(dark.hex.dropFirst(), radix: 16), "\(name) dark")
            XCTAssertEqual(s.dark.alpha, dark.alpha, accuracy: 1e-9, "\(name) dark alpha")
            XCTAssertEqual(s.light.hex, UInt32(light.hex.dropFirst(), radix: 16), "\(name) light")
            XCTAssertEqual(s.light.alpha, light.alpha, accuracy: 1e-9, "\(name) light alpha")
        }
    }

    func testRolesAndLiteralsMatchTheJSON() throws {
        let d = try doc()
        check("roles", d.roles, ThemeTokens.allRoles)
        check("literals", d.literals, ThemeTokens.allLiterals)
    }

    func testNumericScalarsMatchTheJSON() throws {
        var json: [String: Double] = [:]
        for (name, s) in try doc().scalars { if case let .number(n) = s.value { json[name] = n } }
        // Compare name by name (ignoring "." and case: the generator joins "type.caption" into "typeCaption"), so two swapped values fail.
        func norm(_ d: [String: Double]) -> [String: Double] { Dictionary(uniqueKeysWithValues: d.map { ($0.key.replacingOccurrences(of: ".", with: "").lowercased(), $0.value) }) }
        XCTAssertEqual(norm(json), norm(ThemeTokens.allScalars))
    }

    func testCoffeePaletteAndNoEVRoles() {
        XCTAssertEqual(ThemeTokens.accent.dark.hex, 0xF6A04A)
        XCTAssertEqual(ThemeTokens.accent.light.hex, 0xC8742A)
        XCTAssertEqual(ThemeTokens.allRoles["background"]?.dark.hex, 0x100C0A)
        XCTAssertEqual(ThemeTokens.allRoles["background"]?.light.hex, 0xF6EFE4)
        XCTAssertEqual(ThemeTokens.card.dark.hex, 0x19120F)
        XCTAssertEqual(ThemeTokens.card.light.hex, 0xFFFFFF)
        XCTAssertEqual(ThemeTokens.cardSecondary.dark.hex, 0x1C1613)
        XCTAssertEqual(ThemeTokens.cardSecondary.light.hex, 0xEFE5D6)
        XCTAssertEqual(ThemeTokens.border.dark.hex, 0x2A211C)
        XCTAssertEqual(ThemeTokens.border.light.hex, 0xE3D6C4)
        XCTAssertEqual(ThemeTokens.chartPressure, ThemeTokens.accent)
        XCTAssertEqual(ThemeTokens.chartFlow.dark.hex, 0x5FB0C9)
        XCTAssertEqual(ThemeTokens.chartWeight.dark.hex, 0x7FBA6B)
        XCTAssertEqual(ThemeTokens.chartTemp.dark.hex, 0xD98C7A)
        XCTAssertEqual(ThemeTokens.chartTemp.light.hex, 0xB5563F)
        XCTAssertEqual(ThemeTokens.radiusCard, 16)
        XCTAssertEqual(ThemeTokens.radiusInner, 12)
        for name in ["liveFill", "liveBorder", "liveText", "criticalFill"] {
            XCTAssertNotNil(ThemeTokens.allLiterals[name] ?? ThemeTokens.allRoles[name], "\(name) missing")
        }

        // No EV (Rivolt) roles or literals survive.
        let evPrefixes = ["gauge", "route", "charge", "map", "timeline", "mode", "shareCard", "glowGauge", "glowSpark"]
        for key in ThemeTokens.allLiterals.keys {
            XCTAssertFalse(evPrefixes.contains { key.hasPrefix($0) }, "EV literal \(key) is still present")
        }
        for key in ["drive", "home", "away", "awayFill", "fast", "fastFill", "brandMark"] {
            XCTAssertNil(ThemeTokens.allRoles[key], "EV role \(key) is still present")
        }
    }

    /// WCAG relative-luminance contrast ratio (test-only helper).
    private func luminanceRatio(_ a: ThemeTokens.Rgba, _ b: ThemeTokens.Rgba) -> Double {
        func lum(_ c: ThemeTokens.Rgba) -> Double {
            func ch(_ v: UInt32) -> Double {
                let x = Double(v & 0xFF) / 255
                return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * ch(c.hex >> 16) + 0.7152 * ch(c.hex >> 8) + 0.0722 * ch(c.hex)
        }
        let (hi, lo) = (max(lum(a), lum(b)), min(lum(a), lum(b)))
        return (hi + 0.05) / (lo + 0.05)
    }

    func testLightModeTextAndChartLinesMeetAA() {
        let t = ThemeTokens.self
        XCTAssertGreaterThanOrEqual(luminanceRatio(t.textSecondary.light, t.background.light), 4.5, "secondary text on page")
        XCTAssertGreaterThanOrEqual(luminanceRatio(t.textSecondary.light, t.card.light), 4.5, "secondary text on card")
        XCTAssertGreaterThanOrEqual(luminanceRatio(t.textTertiary.light, t.background.light), 4.5, "tertiary text on page")
        XCTAssertGreaterThanOrEqual(luminanceRatio(t.critical.light, t.criticalFill.light), 4.5, "Stop text on its fill")
        for (name, c) in [("chartFlow", t.chartFlow), ("chartWeight", t.chartWeight), ("chartTemp", t.chartTemp)] {
            XCTAssertGreaterThanOrEqual(luminanceRatio(c.light, t.card.light), 4.5, "\(name) on card (light)")
        }
    }

    func testAppearanceDefaultsToDark() {
        let defaults = UserDefaults(suiteName: "ThemeTokensTests-\(UUID().uuidString)")!
        XCTAssertEqual(AppSettings(defaults: defaults).appearance, .dark)
        XCTAssertEqual(Appearance.dark.colorScheme, .dark)
        XCTAssertNil(Appearance.system.colorScheme)
        let s = AppSettings(defaults: defaults)
        s.appearance = .light
        XCTAssertEqual(AppSettings(defaults: defaults).appearance, .light)
    }
}

@MainActor
final class AppearanceWindowsTests: XCTestCase {
    func testWindowOverrideFollowsTheChoiceAndSystemHandsBackToThePhone() {
        let window = UIWindow(frame: .zero)
        AppearanceWindows.apply(.dark, to: [window])
        XCTAssertEqual(window.overrideUserInterfaceStyle, .dark)
        AppearanceWindows.apply(.light, to: [window])
        XCTAssertEqual(window.overrideUserInterfaceStyle, .light)
        AppearanceWindows.apply(.system, to: [window])
        XCTAssertEqual(window.overrideUserInterfaceStyle, .unspecified)
    }
}

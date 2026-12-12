import SwiftUI
import XCTest
import UIKit
@testable import Caffeine

/// ios/design/tokens.json is Rivolt's design file, and ThemeTokens.swift is generated from it. These fail when the two drift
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

    func testDarkIsRivoltsPalette() {
        XCTAssertEqual(ThemeTokens.background.dark.hex, 0x06080C)
        XCTAssertEqual(ThemeTokens.card.dark.hex, 0x0E1115)
        XCTAssertEqual(ThemeTokens.accent.dark.hex, 0x5EE9B5)
        XCTAssertEqual(ThemeTokens.accentFill.dark.hex, 0x00BC7D)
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

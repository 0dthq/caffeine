import SwiftUI
import SwiftData
import UIKit
import XCTest
import CaffeineKit
@testable import Caffeine

/// Renders the Brew dashboard and the Home strip in dark at an iPhone SE width (375 pt) and a Pro Max width (440 pt), writes the PNGs
/// (to $RENDER_OUT when set: CI uploads that folder), and checks the things that went wrong on a phone: labels that would wrap,
/// the Stop button's colour, and the tab order. The system TabView and navigation bar cannot be drawn by ImageRenderer, so the tab
/// order is asserted on `AppTab` instead.
@MainActor
final class LayoutRenderTests: XCTestCase {
    private let widths: [CGFloat] = [375, 440]

    override func setUp() { Theme.registerFonts() }

    private var outDir: URL {
        let base = ProcessInfo.processInfo.environment["RENDER_OUT"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory.appendingPathComponent("renders")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    @discardableResult
    private func render<V: View>(_ name: String, width: CGFloat, scale: CGFloat = 2, page: Bool = true, scheme: ColorScheme = .dark, @ViewBuilder _ content: () -> V) -> UIImage {
        let body = content()
            .padding(page ? 4 * Theme.unit : 0)
            .frame(width: width)
            .background { if page { ThemePageBackground() } }
            .environment(\.colorScheme, scheme)
            .environment(\.dynamicTypeSize, .large)
        let r = ImageRenderer(content: body)
        r.scale = scale
        r.proposedSize = ProposedViewSize(width: width, height: nil)
        let image = r.uiImage ?? UIImage()
        if let data = image.pngData() { try? data.write(to: outDir.appendingPathComponent("\(name)-\(Int(width)).png")) }
        return image
    }

    private func status(extracting: Bool, weight: Double) -> MachineStatus {
        MachineStatus(state: extracting ? "extracting" : "idle", extracting: extracting, loadedProfile: "Damian's LRv2",
                      sensors: .init(p: extracting ? 7.4 : 0.3, f: 1.9, w: weight, t: 25.4, g: 1.8))
    }

    private let profiles = [ProfileSummary(id: "a", name: "Damian's LRv2"), ProfileSummary(id: "b", name: "Mock Lungo")]

    private func dashboard(_ s: MachineStatus) -> some View {
        BrewDashboard(status: s, profiles: profiles, samples: s.extracting ? (0..<30).map { ShotSample(t: Double($0) * 0.5, w: Double($0), f: 2, p: 6, temp: 92) } : [],
                      busy: false, message: nil, dose: 18, onAction: { _ in }, onLoad: { _ in })
    }

    /// The width a one-line `Text` needs at a size, in points.
    private func naturalWidth(_ text: String, _ font: Font) -> CGFloat {
        let r = ImageRenderer(content: Text(text).font(font).fixedSize())
        r.scale = 1
        return r.uiImage?.size.width ?? .infinity
    }

    // MARK: Renders

    func testBrewRendersIdleAndExtractingAtBothWidths() {
        for w in widths {
            let idle = render("brew-idle", width: w) { dashboard(status(extracting: false, weight: -241.1)) }
            let busy = render("brew-extracting", width: w) { dashboard(status(extracting: true, weight: 36.2)) }
            let big = render("brew-weight-4-digits", width: w) { dashboard(status(extracting: false, weight: -1234.5)) }
            for image in [idle, busy, big] {
                XCTAssertEqual(image.size.width, w, accuracy: 1, "rendered at the phone's width")
                XCTAssertGreaterThan(image.size.height, 300)
            }
        }
    }

    private var shotSamples: [ShotSample] {
        (0..<60).map { i in
            let t = Double(i) * 0.5
            return ShotSample(t: t, w: min(40, max(0, (t - 6) * 1.6)), f: t < 6 ? 0.3 : 2.1, p: t < 4 ? t * 2 : 8.5 - (t - 4) * 0.12, temp: 92)
        }
    }

    func testShotRowSparklineAndPlaceholder() throws {
        let container = try ModelContainer(for: ShotRecord.self, BeanBag.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let full = ShotRecord(startedAt: Date(), source: .bookoo, name: "Ethiopia · Lungo", profileName: "Lungo", samples: shotSamples)
        full.rating = 4
        let empty = ShotRecord(startedAt: Date(), source: .bookoo, name: "Synced shot", profileName: "Lungo", samples: [])
        container.mainContext.insert(full); container.mainContext.insert(empty)
        let a = render("shotrow-trace", width: 375) { ShotRow(shot: full) }
        let b = render("shotrow-empty", width: 375) { ShotRow(shot: empty) }
        XCTAssertEqual(a.size.width, 375, accuracy: 1)
        XCTAssertEqual(b.size.width, 375, accuracy: 1)
        let curve = render("sparkline-trace", width: 300, page: false) { Sparkline(samples: shotSamples).frame(height: 64) }
        let flat = render("sparkline-empty", width: 300, page: false) { Sparkline(samples: []).frame(height: 64) }
        XCTAssertGreaterThan(flat.size.height, 0)
        XCTAssertNotEqual(curve.pngData(), flat.pngData())
        XCTAssertFalse(isBlank(flat), "the empty case draws a placeholder, not a blank box")
    }

    private func isBlank(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return true }
        let n = CFDataGetLength(data)
        var i = 3
        while i < n { if p[i] != 0 { return false }; i += 4 }
        return true
    }

    func testShotDetailGraphWithASelectionAtBothWidths() {
        let metrics = ShotMetrics(samples: shotSamples)
        for w in widths {
            let image = render("shot-detail", width: w) {
                VStack(spacing: 4 * Theme.unit) {
                    ShotChart(samples: shotSamples, detail: true, height: 360, initialSelection: 15).themeCard()
                    MetricsRow(metrics: metrics, dose: 18)
                }
            }
            XCTAssertGreaterThan(image.size.height, 520, "the graph is the hero at \(w)")
        }
    }

    func testShotRowSparklineIsBigAndReadoutShowsEveryValue() {
        for w in widths {
            let image = render("shot-row", width: w) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Damian's LRv2").themeText(.value, color: Theme.textPrimary)
                    Sparkline(samples: shotSamples).frame(height: 64)
                }.themeCard()
            }
            XCTAssertGreaterThan(image.size.height, 64)
            render("shot-readout", width: w) { ShotReadout(sample: shotSamples[30]) }
        }
        let chart = ShotChart(samples: shotSamples, initialSelection: 15.2)
        XCTAssertEqual(chart.selectedSample?.t, 15.0)
        XCTAssertNil(ShotChart(samples: shotSamples).selectedSample)
    }

    func testShotChartRendersDarkAndLight() {
        let stages = [StageBand(label: "Pre-infuse", startFraction: 0, endFraction: 0.25, approximate: false),
                      StageBand(label: "Ramp", startFraction: 0.25, endFraction: 0.5, approximate: true),
                      StageBand(label: "Hold", startFraction: 0.5, endFraction: 1, approximate: true)]
        let ghost = shotSamples.map { ShotSample(t: $0.t, w: $0.w * 0.9, f: $0.f, p: $0.p.map { $0 * 0.85 }, temp: $0.temp) }
        for (name, scheme) in [("dark", ColorScheme.dark), ("light", ColorScheme.light)] {
            let image = render("shot-chart-\(name)", width: 375, scheme: scheme) {
                ShotChart(samples: shotSamples, height: 300, stages: stages, ghost: ghost, live: true).themeCard()
            }
            XCTAssertNotNil(image.cgImage, name)
            XCTAssertGreaterThan(image.size.height, 300, name)
        }
    }

    func testShotChartAnimatesLiveEdgeSeam() {
        XCTAssertFalse(ShotChart.animatesLiveEdge(reduceMotion: true, live: true))
        XCTAssertTrue(ShotChart.animatesLiveEdge(reduceMotion: false, live: true))
        XCTAssertFalse(ShotChart.animatesLiveEdge(reduceMotion: false, live: false))
    }

    func testOffScaleFlowClampsIntoTheAxis() {
        // The flow meter reports a sharp negative value at shot end (pump stops, group pressure releases → backflow);
        // without clamping that off-scale point draws the flow line shooting out below the fixed 0...top plot.
        XCTAssertEqual(ShotChart.clampToAxis(-34), 0, "negative backflow clamps to the baseline")
        XCTAssertEqual(ShotChart.clampToAxis(0), 0)
        XCTAssertEqual(ShotChart.clampToAxis(6.3), 6.3, "in-range values are untouched")
        XCTAssertEqual(ShotChart.clampToAxis(ShotChart.top), ShotChart.top)
        XCTAssertEqual(ShotChart.clampToAxis(ShotChart.top + 5), ShotChart.top, "above-scale clamps to the top")
    }

    func testShotsTabIconIsTheShotCurve() {
        XCTAssertEqual(AppTab.shots.icon, "chart.xyaxis.line")
        XCTAssertNotNil(UIImage(systemName: AppTab.shots.icon))
    }

    func testEveryControlIconIsARealSymbol() {
        let all = BrewDashboard.controls(for: status(extracting: false, weight: 0))
            + BrewDashboard.controls(for: status(extracting: false, weight: 0), preheating: true)
            + BrewDashboard.controls(for: status(extracting: true, weight: 1))
            + [BrewDashboard.primary(for: status(extracting: false, weight: 0)),
               BrewDashboard.primary(for: status(extracting: true, weight: 1))].map { BrewDashboard.Control(title: $0.title, action: $0.action, icon: $0.icon, destructive: $0.destructive) }
        for c in all {
            XCTAssertNotNil(UIImage(systemName: c.icon), "\(c.title) icon \(c.icon) is not a real SF Symbol")
        }
    }

    func testPreheatControlLightsWhileWarming() {
        let cold = BrewDashboard.controls(for: status(extracting: false, weight: 0)).first { $0.action == "preheat" }
        XCTAssertEqual(cold?.active, false)
        XCTAssertEqual(cold?.icon, "flame")
        let warming = BrewDashboard.controls(for: status(extracting: false, weight: 0), preheating: true).first { $0.action == "preheat" }
        XCTAssertEqual(warming?.active, true)
        XCTAssertEqual(warming?.icon, "flame.fill", "the flame fills while the group is warming")
    }

    func testControlRowsRenderAtBothWidths() {
        for w in widths {
            render("controls-idle", width: w) {
                VStack(spacing: 8) {
                    Button { } label: { Label("Start", systemImage: "play.fill") }.buttonStyle(ThemePrimaryButtonStyle())
                    Button { } label: { Label("Stop", systemImage: "stop.fill") }.buttonStyle(ThemePrimaryButtonStyle(destructive: true))
                }
            }
        }
    }

    // MARK: Labels never wrap

    func testControlLabelsFitOneLineWithoutShrinking() {
        let font = Theme.sans(ThemeTokens.typeValue, .medium)
        // The control label is a small icon beside the title (ThemeControlLabelStyle), so the title shares the cell with the
        // icon + its gap. Leave room for both, then check the title still fits without shrinking.
        let iconAllowance: CGFloat = 6 * Theme.unit
        for w in widths {
            // Page padding 16 each side, two 8 pt gaps, three columns, 4 pt padding inside a button.
            let cell = (w - 2 * 4 * Theme.unit - 2 * 2 * Theme.unit) / 3 - 2 * Theme.unit - iconAllowance
            for c in BrewDashboard.controls(for: status(extracting: false, weight: 0)) + BrewDashboard.controls(for: status(extracting: true, weight: 0)) {
                XCTAssertLessThanOrEqual(naturalWidth(c.title, font), cell, "\(c.title) at \(w)")
            }
        }
    }

    func testMetricValuesNeedLittleOrNoShrinking() {
        let small = Theme.mono(ThemeTokens.typeTitle, .semibold)
        let big = Theme.mono(ThemeTokens.typeHero, .semibold)
        for w in widths {
            let tile = (w - 2 * 4 * Theme.unit - 3 * 2 * Theme.unit) / 4 - 2 * 3 * Theme.unit
            for v in ["-99.9", "92.5", "100.0"] {
                XCTAssertGreaterThanOrEqual(tile / naturalWidth(v, small), 0.6, "\(v) at \(w)")
            }
            let wide = w - 2 * 4 * Theme.unit - 2 * 3 * Theme.unit - 30
            XCTAssertGreaterThanOrEqual(wide / naturalWidth("-1234.5", big), 0.9, "weight at \(w)")
        }
    }

    // MARK: Colours and order

    func testExtractingShowsStopInTheCriticalColourAndIdleShowsStart() throws {
        let stop = BrewDashboard.primary(for: status(extracting: true, weight: 1))
        XCTAssertEqual(stop, .init(title: "Stop", action: "stop", icon: "stop.fill", destructive: true))
        let start = BrewDashboard.primary(for: status(extracting: false, weight: 1))
        XCTAssertEqual(start.title, "Start")
        XCTAssertFalse(start.destructive)
        XCTAssertEqual(BrewDashboard.controls(for: status(extracting: true, weight: 1)).map(\.title), ["Continue"])
        XCTAssertEqual(BrewDashboard.controls(for: status(extracting: false, weight: 1)).filter(\.destructive).map(\.title), ["Reset", "Exit"])

        // Stop is a calm tonal brick, not the bright solid critical fill; Start is the accent button colour.
        func fill(_ destructive: Bool) throws -> (Int, Int, Int) {
            let image = render("primary-\(destructive ? "stop" : "start")", width: 300, scale: 1, page: false) {
                Button { } label: { Label(destructive ? "Stop" : "Start", systemImage: "play") }.buttonStyle(ThemePrimaryButtonStyle(destructive: destructive))
            }
            return try pixel(image, x: 6, y: Int(image.size.height / 2))
        }
        func rgb(_ h: UInt32) -> (Int, Int, Int) { (Int(h >> 16) & 255, Int(h >> 8) & 255, Int(h) & 255) }
        func dist(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Int { abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2) }
        let s = try fill(true), a = try fill(false)
        let c = rgb(ThemeTokens.critical.dark.hex), g = rgb(ThemeTokens.accentButton.dark.hex)
        XCTAssertGreaterThan(dist(s, c), 60, "Stop is muted, not the solid critical fill: \(s) vs \(c)")
        XCTAssertLessThan(dist(a, g), 12, "Start is the accent button: \(a) vs \(g)")
    }

    // MARK: Brew strip and controls

    func testBrewStripOneLineAtSEWidth() {
        for w in widths {
            for name in ["Preheating", "Extracting"] {
                let image = render("brew-strip", width: w) { BrewStatusStrip(phase: name, temp: 92.4) }
                // One line: the strip is its minimum height plus the page padding, never two lines tall.
                XCTAssertLessThanOrEqual(image.size.height, 10 * Theme.unit + 8 * Theme.unit + 1, "\(name) at \(w)")
            }
        }
        let image = render("brew-dashboard-se", width: 375) { dashboard(status(extracting: true, weight: 36.2)) }
        XCTAssertEqual(image.size.width, 375, accuracy: 1)
        XCTAssertEqual(BrewDashboard.facts(dose: 18, weight: 36, samples: []).peakBar, nil)
        XCTAssertEqual(BrewDashboard.facts(dose: 18, weight: 36, samples: shotSamples).ratio ?? 0, 2, accuracy: 0.01)
    }

    func testBrewEmptyStateHostsSetup() {
        XCTAssertEqual(MachineSetupCard.findTitle, "Find my machine")
        for w in widths {
            let image = render("brew-setup", width: w) { MachineSetupCard(headline: "Set up your machine") }
            XCTAssertGreaterThan(image.size.height, 10 * Theme.unit, "card renders at \(w)")
            XCTAssertEqual(image.size.width, w, accuracy: 1)
        }
        let searching = render("brew-setup-searching", width: 375) { MachineSetupCard(headline: "Set up your machine", searching: true) }
        XCTAssertGreaterThan(searching.size.height, 0)
    }

    func testSettingsAppearanceSegmentedFirst() {
        XCTAssertEqual(Appearance.allCases, [.dark, .light, .system])
        XCTAssertEqual(Appearance.allCases.map(\.title), ["Dark", "Light", "Auto"])
    }

    func testBrewControlsNoMidWordWrap() {
        for w in widths {
            let cell = (w - 2 * 4 * Theme.unit - 2 * 2 * Theme.unit) / 3
            for c in BrewDashboard.controls(for: status(extracting: false, weight: 0)) {
                let one = render("ctl-ref", width: 200, page: false) { Button { } label: { Label(c.title, systemImage: c.icon) }.buttonStyle(ThemeControlButtonStyle(destructive: c.destructive)) }
                let fit = render("ctl-fit", width: cell, page: false) { Button { } label: { Label(c.title, systemImage: c.icon) }.buttonStyle(ThemeControlButtonStyle(destructive: c.destructive)) }
                XCTAssertEqual(fit.size.height, one.size.height, accuracy: 1, "\(c.title) stays on one line at \(w)")
            }
        }
    }

    private func pixel(_ image: UIImage, x: Int, y: Int) throws -> (Int, Int, Int) {
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = try XCTUnwrap(CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: -x, y: -(cg.height - 1 - y), width: cg.width, height: cg.height))
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }

    func testBeansActiveBagCard() throws {
        let container = try ModelContainer(for: ShotRecord.self, BeanBag.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let active = BeanBag(name: "Washed Gesha", roaster: "Onyx", origin: "Ethiopia", process: "Washed", roastLevel: "Light",
                             roastDate: Calendar.current.date(byAdding: .day, value: -9, to: Date()), isActive: true)
        active.defaultGrind = "14.5"; active.defaultGrindRPM = 600
        let other = BeanBag(name: "House", roaster: "Local")
        container.mainContext.insert(active); container.mainContext.insert(other)
        XCTAssertTrue(BeanListOrder.active(in: [other, active]) === active)
        XCTAssertEqual(BeanListOrder.others(in: [other, active]).count, 1)
        XCTAssertNil(BeanListOrder.active(in: [other]))
        let card = render("beans-active", width: 375) { ActiveBagCard(bean: active) }
        let row = render("beans-row", width: 375) { BeanRow(bean: other) }
        XCTAssertFalse(isBlank(card))
        XCTAssertGreaterThan(card.size.height, row.size.height)
        _ = render("beans-active-light", width: 375, scheme: .light) { ActiveBagCard(bean: active) }
    }

    func testProfilesLoadedPinnedRow() {
        let ps = [ProfileSummary(id: "a", name: "Alpha"), ProfileSummary(id: "b", name: "Bravo"), ProfileSummary(id: "c", name: "Charlie")]
        XCTAssertEqual(ProfileOrder.sorted(ps, loadedName: "Charlie").map(\.name), ["Charlie", "Alpha", "Bravo"])
        XCTAssertEqual(ProfileOrder.sorted(ps, loadedName: nil).map(\.name), ["Alpha", "Bravo", "Charlie"])
        XCTAssertEqual(ProfileOrder.sorted(ps, loadedName: "Nope").map(\.name), ["Alpha", "Bravo", "Charlie"])
        let loaded = render("profile-row-loaded", width: 375) { ProfileRow(profile: ps[2], client: nil, isLoaded: true) }
        let plain = render("profile-row-plain", width: 375) { ProfileRow(profile: ps[2], client: nil, isLoaded: false) }
        XCTAssertNotEqual(loaded.pngData(), plain.pngData(), "the LOADED pill changes the row")
        _ = render("profile-row-light", width: 375, scheme: .light) { ProfileRow(profile: ps[2], client: nil, isLoaded: true) }
    }

    func testTabOrderHasBeansThirdProfilesLastAndNoSettings() {
        XCTAssertEqual(AppTab.allCases, [.brew, .shots, .beans, .profiles])
        XCTAssertEqual(AppTab.defaultTab, .brew)
    }

    // MARK: Polish 1.4.0

    func testShotRowMetaLinesAreFullAndOneSize() {
        let m = ShotMetrics(samples: shotSamples)
        XCTAssertEqual(ShotRow.numbers(m), String(format: "%.0f s · %.1f g · %.1f bar", m.duration, m.finalWeight, m.peakPressure ?? 0))
        let longest = Date(timeIntervalSince1970: 1_797_000_000).formatted(ShotRow.dateStyle) + " · Decent Scale"
        // Each line at the row's 12 pt mono has to fit a 375 pt phone's row (343 pt minus the list inset) without shrinking.
        XCTAssertLessThan(naturalWidth(longest, Theme.mono(12, .medium)), 300)
        XCTAssertLessThan(naturalWidth(ShotRow.numbers(m), Theme.mono(12, .medium)), 300)
    }

    func testMetricTilesShareOneTopAndHeight() {
        for w in widths {
            let row = render("metrics-aligned", width: w) {
                MetricsRow(metrics: ShotMetrics(samples: shotSamples), dose: 18)
            }
            XCTAssertGreaterThan(row.size.height, 0)
        }
        // A tile without a unit (Ratio) must fill its row's height, not sit centred at its own shorter height: in a 120 pt frame
        // its card has to reach the bottom edge (translucent shadow pixels below it do not count).
        let scale: CGFloat = 2
        let image = render("tile-fills", width: 120, scale: scale, page: false) {
            ThemeMetricTile(label: "Ratio", value: "1:2.0").frame(height: 120, alignment: .top)
        }
        XCTAssertGreaterThan(lowestSolidRow(image), 0.95 * 120 * scale, "the tile's card reaches the bottom of its row")
    }

    /// The lowest pixel row holding a fairly opaque pixel (alpha above 100 of 255).
    private func lowestSolidRow(_ image: UIImage) -> CGFloat {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return 0 }
        let w = cg.width, h = cg.height, bpr = cg.bytesPerRow
        for y in stride(from: h - 1, through: 0, by: -1) {
            for x in 0..<w where p[y * bpr + x * 4 + 3] > 100 { return CGFloat(y + 1) }
        }
        return 0
    }

    func testBrewIdleShowsLastShotPeak() {
        let samples: [ShotSample] = []
        XCTAssertEqual(BrewDashboard.facts(dose: 18, weight: 36, samples: samples, lastPeak: 8.7).peakBar, 8.7)
        XCTAssertNil(BrewDashboard.facts(dose: 18, weight: 36, samples: samples, lastPeak: nil).peakBar)
        XCTAssertEqual(BrewDashboard.facts(dose: 18, weight: 36, samples: shotSamples, lastPeak: 3).peakBar, shotSamples.compactMap(\.p).max())
    }

    func testBrewCardBeforeTheFirstStatusIsIdleAndWaiting() {
        let before = BrewView.card(live: nil, actionBusy: false)
        XCTAssertEqual(before.status.state, "idle")
        XCTAssertFalse(before.status.extracting)
        XCTAssertTrue(before.busy, "buttons wait for the first live status")
        let live = MachineStatus(state: "extracting", extracting: true)
        XCTAssertEqual(BrewView.card(live: live, actionBusy: false).status, live)
        XCTAssertFalse(BrewView.card(live: live, actionBusy: false).busy)
        XCTAssertTrue(BrewView.card(live: live, actionBusy: true).busy)
    }

    func testBrewRendersBeforeTheFirstStatus() {
        for w in widths {
            let image = render("brew-no-status", width: w) {
                BrewDashboard(status: MachineStatus(state: "idle"), profiles: [], samples: [], busy: true, message: nil, dose: 18,
                              onAction: { _ in }, onLoad: { _ in })
            }
            XCTAssertGreaterThan(image.size.height, 300, "the machine card shows before any live status")
        }
    }
}

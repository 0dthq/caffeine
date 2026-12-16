import SwiftUI
import Charts
import CaffeineKit

/// One line on the shot graph. The graph has two axes (bar and ml/s left, grams right); the readout shows the real values.
enum ShotSeries: String, CaseIterable, Identifiable {
    case weight = "Weight", yield = "Yield", flow = "Flow", pressure = "Pressure", temperature = "Temp"
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .weight: return Theme.chartWeight
        case .yield: return Theme.textSecondary
        case .flow: return Theme.chartFlow
        case .pressure: return Theme.chartPressure
        case .temperature: return Theme.chartTemp
        }
    }
    var unit: String {
        switch self {
        case .weight: return "g"
        case .yield: return "g/s"
        case .flow: return "ml/s"
        case .pressure: return "bar"
        case .temperature: return "°C"
        }
    }
}

/// The values at one moment of a shot, shown as the user scrubs the graph.
struct ShotReadout: View {
    let sample: ShotSample
    /// The Temp column shows only when the temperature trace is on; off (the default) it drops so the four remaining labels aren't truncated.
    var showTemp = true

    var body: some View {
        HStack(spacing: 2 * Theme.unit) {
            cell("Time", String(format: "%.1f", sample.t), "s", Theme.textPrimary)
            cell("Pressure", sample.p.map { String(format: "%.1f", $0) } ?? "–", "bar", ShotSeries.pressure.color)
            cell("Flow", sample.f.map { String(format: "%.1f", $0) } ?? "–", "ml/s", ShotSeries.flow.color)
            cell("Weight", String(format: "%.1f", sample.w), "g", ShotSeries.weight.color)
            if showTemp, let t = sample.temp { cell("Temp", String(format: "%.0f", t), "°C", ShotSeries.temperature.color) }
        }
        .accessibilityElement(children: .combine)
    }

    private func cell(_ label: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Text(label).themeText(.caption).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(Theme.mono(ThemeTokens.typeValue, .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
            Text(unit).themeText(.caption).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Lays out content-sized subviews left to right, wrapping to the next line when the row is full. Used for the stage chips, so each
/// keeps its full name (never truncated) however many stages a profile has.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > maxWidth { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : max(0, x - spacing), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + s.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            v.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
        }
    }
}

/// A small numbered circle marking a profile stage, shared by the badges on the graph and the chips beneath it.
struct StageBadge: View {
    let number: Int
    let active: Bool
    var body: some View {
        Text("\(number)")
            .font(Theme.mono(10, .semibold))
            .foregroundStyle(active ? Theme.onAccentPill : Theme.textSecondary)
            .frame(width: 4.5 * Theme.unit, height: 4.5 * Theme.unit)
            .background(Circle().fill(active ? Theme.accent : Theme.cardSecondary))
            .overlay(Circle().strokeBorder(Theme.border, lineWidth: active ? 0 : 1))
    }
}

/// The shot graph: large, drag or tap to read the values at that moment, tap a legend chip to hide a line. With `detail`, the reading sits
/// in a fixed slot above the graph so touching the curve never shifts it (a short espresso shot fits whole, so there is no time zoom).
struct ShotChart: View {
    let samples: [ShotSample]
    var detail = false
    var height: CGFloat = 260
    /// Seconds to start with a selection shown (tests and previews); nil starts with none.
    var initialSelection: Double? = nil
    /// Profile stages drawn as faint bands behind the curves (fractions of the shot's duration). Empty draws none.
    var stages: [StageBand] = []
    /// A previous shot drawn as faint dashed pressure and weight lines on the same seconds axis. Empty draws none.
    var ghost: [ShotSample] = []
    /// A shot being drawn right now: the newest point gets a glowing endpoint (which only pulses when Reduce Motion is off).
    var live = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    /// The last moment touched, kept after the finger lifts so the values can be read without covering the graph.
    @State private var shown: Double?
    @State private var hidden: Set<ShotSeries> = []

    init(samples: [ShotSample], detail: Bool = false, height: CGFloat = 260, initialSelection: Double? = nil,
         stages: [StageBand] = [], ghost: [ShotSample] = [], live: Bool = false) {
        self.samples = samples; self.detail = detail; self.height = height; self.initialSelection = initialSelection
        self.stages = stages; self.ghost = ghost; self.live = live
        let m = max(samples.map(\.w).max() ?? 0, 1)
        self.weightMax = (m / Self.top).rounded(.up) * Self.top
        _shown = State(initialValue: initialSelection)
        _hidden = State(initialValue: [.yield, .temperature])   // pressure + flow are the heroes; temp starts off (near-constant), its chip adds it back
    }

    private struct Point: Identifiable {
        let id: Int
        let t: Double
        let value: Double
        let series: ShotSeries
    }

    /// The graph has two axes like the web chart: bar and ml/s on the left (0 to 12), grams on the right. Everything is drawn on the left
    /// range, with weight stretched to it and temperature in its own band, so pressure is not squashed by the weight's size.
    static let top = 12.0
    /// Computed once per chart, not per point.
    private let weightMax: Double
    private var tempRange: ClosedRange<Double> { 70...110 }

    private func plot(_ series: ShotSeries, _ raw: Double) -> Double {
        let v: Double
        switch series {
        case .pressure, .flow, .yield: v = raw
        case .weight: v = raw / weightMax * Self.top
        case .temperature: v = (raw - tempRange.lowerBound) / (tempRange.upperBound - tempRange.lowerBound) * Self.top
        }
        return Self.clampToAxis(v)
    }

    /// Clamp a mapped value into the fixed 0...top axis, so an off-scale sensor reading can't draw a mark outside the plot.
    /// The flow meter briefly reports a sharp NEGATIVE value at shot end (the pump stops and group pressure releases, so it
    /// sees backflow), and Swift Charts does not clip a mark to the y-domain — so without this that point draws the flow
    /// line shooting out below the plot. Clamped, the end reads as flow easing back to the baseline. The readout (which
    /// never calls plot) still shows the true unclamped value.
    static func clampToAxis(_ v: Double) -> Double { min(max(v, 0), top) }

    /// Whether the live endpoint's glow pulses. Reduce Motion keeps it static (the endpoint itself still shows).
    static func animatesLiveEdge(reduceMotion: Bool, live: Bool) -> Bool { live && !reduceMotion }

    private var duration: Double { max(samples.map(\.t).max() ?? 0, 0.001) }

    /// The ghost's pressure line only, clipped to the current shot's length so a longer reference shot never trails off past the
    /// plot, and on the same scale as the live lines — a faint comparison behind the heroes.
    private var ghostPoints: [Point] {
        var out: [Point] = []
        for (i, s) in downsample(ghost.filter { $0.t <= duration }, limit: 200).enumerated() {
            if let p = s.p, !hidden.contains(.pressure) { out.append(Point(id: i, t: s.t, value: plot(.pressure, p), series: .pressure)) }
        }
        return out
    }

    private var liveEnd: ShotSample? { live ? samples.last(where: { $0.p != nil }) ?? samples.last : nil }

    private var thin: [ShotSample] { downsample(samples, limit: 300) }

    private var points: [Point] {
        let thin = thin
        var out: [Point] = []
        for (i, s) in thin.enumerated() {
            out.append(Point(id: i * 4, t: s.t, value: plot(.weight, s.w), series: .weight))
            if let f = s.f { out.append(Point(id: i * 4 + 1, t: s.t, value: plot(.flow, f), series: .flow)) }
            if let p = s.p { out.append(Point(id: i * 4 + 2, t: s.t, value: plot(.pressure, p), series: .pressure)) }
            if let c = s.temp { out.append(Point(id: i * 4 + 3, t: s.t, value: plot(.temperature, c), series: .temperature)) }
        }
        return out.filter { !hidden.contains($0.series) }
    }

    private var present: [ShotSeries] {
        ShotSeries.allCases.filter { series in
            switch series {
            case .yield: return false   // removed: scale-derived flow, redundant with Flow
            case .flow: return samples.contains { $0.f != nil }
            case .pressure: return samples.contains { $0.p != nil }
            case .temperature: return samples.contains { $0.temp != nil }
            default: return true
            }
        }
    }

    /// The sample nearest the selected time.
    var selectedSample: ShotSample? {
        guard let t = shown else { return nil }
        return samples.min { abs($0.t - t) < abs($1.t - t) }
    }

    /// Only the weight line's points, for the soft cumulative fill behind the hero lines — the "cup filling" backdrop.
    private var weightPoints: [Point] { points.filter { $0.series == .weight } }

    /// Pressure and flow are the hero curves (bold); weight is a thin secondary trace over its soft fill; temperature (when shown) is thin.
    static func lineWidth(_ series: ShotSeries) -> CGFloat {
        switch series {
        case .pressure: return 2.8
        case .flow: return 2.4
        case .weight: return 1.4
        case .temperature: return 1.6
        case .yield: return 1.4
        }
    }

    /// The stage the current selection falls in — lights up its band, its badge, its chip and the readout pill. Nil when nothing is selected.
    private var selectedStage: Int? { shown.flatMap { stageIndex(at: $0, in: stages, duration: duration) } }

    /// A numbered stage chip per band, wrapping under the graph, so every stage is named in full (never truncated) and tied to its
    /// numbered badge on the graph. The current stage lights up as the graph is scrubbed.
    @ViewBuilder private var stageLegend: some View {
        if !stages.isEmpty {
            FlowLayout(spacing: 2 * Theme.unit) {
                ForEach(Array(stages.enumerated()), id: \.offset) { i, band in
                    let on = selectedStage == i
                    HStack(spacing: Theme.unit) {
                        StageBadge(number: i + 1, active: on)
                        Text(band.label).themeText(.caption, color: on ? Theme.textPrimary : Theme.textSecondary).lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, 2 * Theme.unit).padding(.vertical, Theme.unit)
                    .background(Capsule().fill(on ? Theme.accent.opacity(0.14) : Color.clear))
                    .overlay(Capsule().strokeBorder(on ? Theme.accent.opacity(0.5) : Theme.border, lineWidth: 1))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Profile stages: " + stages.map(\.label).joined(separator: ", "))
        }
    }

    /// The numbered badges drawn on the graph at each band's start, matching the chips below.
    @ViewBuilder private func stageBadges(proxy: ChartProxy, geo: GeometryProxy) -> some View {
        if let frame = proxy.plotFrame {
            let rect = geo[frame]
            ForEach(Array(stages.enumerated()), id: \.offset) { i, band in
                if let x = proxy.position(forX: (band.startFraction + band.endFraction) / 2 * duration) {
                    StageBadge(number: i + 1, active: selectedStage == i)
                        .position(x: rect.minX + x, y: rect.minY + 9)
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3 * Theme.unit) {
            readout
            chart
            stageLegend
            legend
        }
    }

    /// The reading above the graph. On the detail graph it is a slot of fixed height, so touching the graph never moves it.
    /// On the live card the hint takes only its own line, so a reading appearing there shifts the graph down by the difference.
    @ViewBuilder private var readout: some View {
        Group {
            if let s = selectedSample {
                ShotReadout(sample: s, showTemp: !hidden.contains(.temperature))
            } else {
                Text("Tap the graph, or touch and hold then drag, to read a moment")
                    .themeText(.subline).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        // The detail graph keeps a slot of fixed height so touching it never moves it. The live card has no spare band: the
        // hint takes its own line height, and a reading takes its own when one is shown.
        .frame(minHeight: detail ? 14 * Theme.unit : nil)
        .contentShape(Rectangle())
        .onTapGesture { shown = nil }
    }

    private var legend: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 22 * Theme.unit), spacing: 2 * Theme.unit)], alignment: .leading, spacing: 2 * Theme.unit) {
            ForEach(present) { series in
                let off = hidden.contains(series)
                Button {
                    if off { hidden.remove(series) } else { hidden.insert(series) }
                } label: {
                    HStack(spacing: Theme.unit) {
                        Circle().fill(off ? Theme.textTertiary : series.color).frame(width: 2 * Theme.unit, height: 2 * Theme.unit)
                        Text(series.rawValue).themeText(.caption, color: off ? Theme.textTertiary : Theme.textSecondary).lineLimit(1)
                    }
                    .padding(.horizontal, 2 * Theme.unit)
                    .frame(maxWidth: .infinity, minHeight: 8 * Theme.unit)
                    .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(series.rawValue)
                .accessibilityAddTraits(off ? [] : .isSelected)
            }
        }
    }

    private func startPulse() {
        if Self.animatesLiveEdge(reduceMotion: reduceMotion, live: live) {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        } else {
            withAnimation(nil) { pulse = false }
        }
    }

    @ViewBuilder private var chart: some View {
        let base = Chart {
            ForEach(Array(stages.enumerated()), id: \.offset) { i, band in
                RectangleMark(xStart: .value("Stage start", band.startFraction * duration), xEnd: .value("Stage end", band.endFraction * duration))
                    .foregroundStyle(Theme.accent.opacity(selectedStage == i ? 0.16 : (i % 2 == 0 ? 0.03 : 0.07)))
            }
            ForEach(weightPoints) { p in
                AreaMark(x: .value("Seconds", p.t), y: .value("Value", p.value))
                    .foregroundStyle(LinearGradient(colors: [ShotSeries.weight.color.opacity(0.13), ShotSeries.weight.color.opacity(0.015)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.catmullRom)
            }
            ForEach(ghostPoints) { p in
                LineMark(x: .value("Seconds", p.t), y: .value("Value", p.value), series: .value("Series", "Ghost " + p.series.rawValue))
                    .foregroundStyle(p.series.color.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 4]))
                    .interpolationMethod(.catmullRom)
            }
            // Weight is NOT a line: grams don't belong on the bar·ml/s axis (42 g indexed to it climbs to the top and flat-lines,
            // dominating the real curves). It lives as the soft area backdrop above and as the honest gram number in the readout.
            // Pressure and flow are the only two lines, on the honest bar·ml/s axis — the espresso-standard shot graph.
            ForEach(points.filter { $0.series != .weight }) { p in
                LineMark(x: .value("Seconds", p.t), y: .value("Value", p.value), series: .value("Series", p.series.rawValue))
                    .foregroundStyle(p.series.color)
                    .lineStyle(StrokeStyle(lineWidth: Self.lineWidth(p.series), lineCap: .round, lineJoin: .round, dash: p.series == .temperature ? [4, 3] : []))
                    .interpolationMethod(.catmullRom)
            }
            if let e = liveEnd, !hidden.contains(.pressure) {
                let y = plot(.pressure, e.p ?? 0)
                PointMark(x: .value("Seconds", e.t), y: .value("Value", y))
                    .symbolSize(pulse ? 520 : 300)
                    .foregroundStyle(ShotSeries.pressure.color.opacity(pulse ? 0.18 : 0.30))
                PointMark(x: .value("Seconds", e.t), y: .value("Value", y))
                    .symbolSize(60)
                    .foregroundStyle(ShotSeries.pressure.color)
                    .shadow(color: ShotSeries.pressure.color.opacity(0.9), radius: 6)
            }
            if let s = selectedSample {
                RuleMark(x: .value("Selected", s.t))
                    .foregroundStyle(Theme.textPrimary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                if !hidden.contains(.pressure), let p = s.p {
                    PointMark(x: .value("Seconds", s.t), y: .value("Value", plot(.pressure, p))).foregroundStyle(ShotSeries.pressure.color)
                }
                if !hidden.contains(.flow), let f = s.f {
                    PointMark(x: .value("Seconds", s.t), y: .value("Value", plot(.flow, f))).foregroundStyle(ShotSeries.flow.color)
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    stageBadges(proxy: proxy, geo: geo).allowsHitTesting(false)
                    // A tap reads that moment; touch and hold, then drag, scrubs. Done with UIKit recognizers: a plain swipe
                    // fails them at once, so the surrounding page keeps scrolling.
                    ScrubTouchView { x in
                        guard let frame = proxy.plotFrame else { return }
                        if let t: Double = proxy.value(atX: x - geo[frame].origin.x) { shown = t }
                    }
                }
            }
        }
        .chartXAxisLabel { Text("seconds · bar · ml/s").lineLimit(2).minimumScaleFactor(0.6) }
        .chartLegend(.hidden)
        // Belt-and-suspenders with the clamp in plot(): confine every mark to the plot rectangle, so a smooth curve that
        // overshoots the domain between two points (catmullRom can dip below 0 near a steep drop) can never spill out either.
        .chartPlotStyle { $0.clipped() }
        .chartYScale(domain: 0...Self.top)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 3, 6, 9, 12]) { v in
                AxisGridLine().foregroundStyle(Theme.border)
                AxisValueLabel { if let d = v.as(Double.self) { Text(String(format: "%.0f", d)).foregroundStyle(Theme.textTertiary) } }
            }
        }
        .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.textTertiary) } }
        .frame(height: height)
        .accessibilityLabel("Shot graph")
        .onAppear { startPulse() }
        .onChange(of: reduceMotion) { _, _ in startPulse() }
        .onChange(of: live) { _, _ in startPulse() }
        base
    }
}

/// Duration, yield, ratio and peak pressure, right under the graph.
struct MetricsRow: View {
    let metrics: ShotMetrics
    var dose: Double = 0

    var body: some View {
        HStack(alignment: .top, spacing: 2 * Theme.unit) {
            ThemeMetricTile(label: "Time", value: String(format: "%.0f", metrics.duration), unit: "s", compact: true)
            ThemeMetricTile(label: "Out", value: String(format: "%.1f", metrics.finalWeight), unit: "g", compact: true)
            if let r = metrics.ratio(dose: dose) { ThemeMetricTile(label: "Ratio", value: String(format: "1:%.1f", r), compact: true) }
            if let p = metrics.peakPressure { ThemeMetricTile(label: "Peak", value: String(format: "%.1f", p), unit: "bar", compact: true) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The shot's curve for lists: weight with pressure behind it, each on its own scale so both show their shape.
struct Sparkline: View {
    let samples: [ShotSample]

    var body: some View {
        if samples.isEmpty {
            placeholder
        } else {
            trace
        }
    }

    /// Machine-synced shots can arrive without a trace: a calm baseline and a muted caption instead of an empty chart.
    private var placeholder: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            Text("No trace").font(Theme.sans(11)).foregroundStyle(Theme.textTertiary)
            Capsule().fill(Theme.border).frame(height: 2)
        }
        .accessibilityHidden(true)
    }

    private var trace: some View {
        let thin = downsample(samples, limit: 60)
        let wMax = max(thin.map(\.w).max() ?? 0, 1)
        return Chart {
            ForEach(Array(thin.enumerated()), id: \.offset) { _, s in
                LineMark(x: .value("t", s.t), y: .value("g", s.w / wMax), series: .value("s", "w"))
                    .foregroundStyle(ShotSeries.weight.color).lineStyle(StrokeStyle(lineWidth: 2.5)).interpolationMethod(.monotone)
            }
            ForEach(Array(thin.enumerated()), id: \.offset) { _, s in
                if let p = s.p {
                    LineMark(x: .value("t", s.t), y: .value("g", p / ShotChart.top), series: .value("s", "p"))
                        .foregroundStyle(ShotSeries.pressure.color.opacity(0.8)).lineStyle(StrokeStyle(lineWidth: 1.5)).interpolationMethod(.monotone)
                }
            }
        }
        .chartYScale(domain: 0...1.05)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityHidden(true)
    }
}

/// A clear view that reports a tap, or a touch-and-hold followed by a drag, as an x position in its own coordinates.
/// A quick swipe fails both recognizers immediately, so a surrounding scroll view still gets it.
struct ScrubTouchView: UIViewRepresentable {
    let onPick: (CGFloat) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.held(_:)))
        hold.minimumPressDuration = 0.2
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(hold)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.onPick = onPick }
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject {
        var onPick: (CGFloat) -> Void
        init(onPick: @escaping (CGFloat) -> Void) { self.onPick = onPick }
        @objc func tapped(_ g: UITapGestureRecognizer) { if g.state == .ended { onPick(g.location(in: g.view).x) } }
        @objc func held(_ g: UILongPressGestureRecognizer) {
            if g.state == .began || g.state == .changed { onPick(g.location(in: g.view).x) }
        }
    }
}

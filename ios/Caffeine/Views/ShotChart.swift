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

    var body: some View {
        HStack(spacing: 2 * Theme.unit) {
            cell("Time", String(format: "%.1f", sample.t), "s", Theme.textPrimary)
            cell("Pressure", sample.p.map { String(format: "%.1f", $0) } ?? "–", "bar", ShotSeries.pressure.color)
            cell("Flow", sample.f.map { String(format: "%.1f", $0) } ?? "–", "ml/s", ShotSeries.flow.color)
            cell("Weight", String(format: "%.1f", sample.w), "g", ShotSeries.weight.color)
            if let t = sample.temp { cell("Temp", String(format: "%.0f", t), "°C", ShotSeries.temperature.color) }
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

/// The shot graph: large, drag or tap to read the values at that moment, tap a legend chip to hide a line. With `zoomable`, a picker narrows
/// the window and the chart scrolls (scrubbing then reads the visible part).
struct ShotChart: View {
    let samples: [ShotSample]
    var zoomable = false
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
    @State private var window: Double = 0
    /// The last moment touched, kept after the finger lifts so the values can be read without covering the graph.
    @State private var shown: Double?
    @State private var hidden: Set<ShotSeries> = []

    init(samples: [ShotSample], zoomable: Bool = false, height: CGFloat = 260, initialSelection: Double? = nil,
         stages: [StageBand] = [], ghost: [ShotSample] = [], live: Bool = false) {
        self.samples = samples; self.zoomable = zoomable; self.height = height; self.initialSelection = initialSelection
        self.stages = stages; self.ghost = ghost; self.live = live
        let m = max(samples.map(\.w).max() ?? 0, 1)
        self.weightMax = (m / Self.top).rounded(.up) * Self.top
        _shown = State(initialValue: initialSelection)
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
        switch series {
        case .pressure, .flow, .yield: return raw
        case .weight: return raw / weightMax * Self.top
        case .temperature: return (raw - tempRange.lowerBound) / (tempRange.upperBound - tempRange.lowerBound) * Self.top
        }
    }

    /// Whether the live endpoint's glow pulses. Reduce Motion keeps it static (the endpoint itself still shows).
    static func animatesLiveEdge(reduceMotion: Bool, live: Bool) -> Bool { live && !reduceMotion }

    private var duration: Double { max(samples.map(\.t).max() ?? 0, 0.001) }

    /// The ghost's pressure and weight, on the same plot scale as the live lines.
    private var ghostPoints: [Point] {
        var out: [Point] = []
        for (i, s) in downsample(ghost, limit: 200).enumerated() {
            if let p = s.p, !hidden.contains(.pressure) { out.append(Point(id: i * 2, t: s.t, value: plot(.pressure, p), series: .pressure)) }
            if !hidden.contains(.weight) { out.append(Point(id: i * 2 + 1, t: s.t, value: plot(.weight, s.w), series: .weight)) }
        }
        return out
    }

    private var liveEnd: ShotSample? { live ? samples.last(where: { $0.p != nil }) ?? samples.last : nil }

    private var thin: [ShotSample] { downsample(samples, limit: 300) }

    private var points: [Point] {
        let thin = thin
        var out: [Point] = []
        let yield = YieldRate.series(thin)
        for (i, s) in thin.enumerated() {
            out.append(Point(id: i * 5, t: s.t, value: plot(.yield, yield[i]), series: .yield))
            out.append(Point(id: i * 5 + 1, t: s.t, value: plot(.weight, s.w), series: .weight))
            if let f = s.f { out.append(Point(id: i * 5 + 2, t: s.t, value: plot(.flow, f), series: .flow)) }
            if let p = s.p { out.append(Point(id: i * 5 + 3, t: s.t, value: plot(.pressure, p), series: .pressure)) }
            if let c = s.temp { out.append(Point(id: i * 5 + 4, t: s.t, value: plot(.temperature, c), series: .temperature)) }
        }
        return out.filter { !hidden.contains($0.series) }
    }

    private var present: [ShotSeries] {
        ShotSeries.allCases.filter { series in
            switch series {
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

    var body: some View {
        VStack(alignment: .leading, spacing: 3 * Theme.unit) {
            if zoomable {
                ThemeSegmented(options: [("All", 0.0), ("30 s", 30.0), ("15 s", 15.0), ("8 s", 8.0)].map { .init(id: $0.1, label: $0.0) }, selection: $window,
                               accessibilityName: "Zoom", fillsWidth: true)
            }
            readout
            chart
            legend
        }
    }

    /// The reading above the graph. On the zoomable detail graph it is a slot of fixed height, so touching the graph never moves it.
    /// On the live card the hint takes only its own line, so a reading appearing there shifts the graph down by the difference.
    @ViewBuilder private var readout: some View {
        Group {
            if let s = selectedSample {
                ShotReadout(sample: s)
            } else {
                Text(zoomable && window > 0 ? "Drag along the shot. Pick All to read a moment" : "Tap the graph, or touch and hold then drag, to read a moment")
                    .themeText(.subline).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        // The detail graph keeps a slot of fixed height so touching it never moves it. The live card has no spare band: the
        // hint takes its own line height, and a reading takes its own when one is shown.
        .frame(minHeight: zoomable ? 14 * Theme.unit : nil)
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
                    .foregroundStyle(Theme.accent.opacity(i % 2 == 0 ? 0.08 : 0.14))
                    .annotation(position: .top, alignment: .leading, spacing: 0) {
                        Text(band.label).font(Theme.mono(9)).foregroundStyle(Theme.textTertiary).lineLimit(1).minimumScaleFactor(0.6)
                    }
            }
            ForEach(ghostPoints) { p in
                LineMark(x: .value("Seconds", p.t), y: .value("Value", p.value), series: .value("Series", "Ghost " + p.series.rawValue))
                    .foregroundStyle(p.series.color.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .interpolationMethod(.monotone)
            }
            ForEach(points) { p in
                LineMark(x: .value("Seconds", p.t), y: .value("Value", p.value), series: .value("Series", p.series.rawValue))
                    .foregroundStyle(p.series.color)
                    .lineStyle(StrokeStyle(lineWidth: p.series == .weight ? 3 : 2, dash: p.series == .temperature ? [4, 3] : []))
                    .interpolationMethod(.monotone)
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
                if !hidden.contains(.weight) { PointMark(x: .value("Seconds", s.t), y: .value("Value", plot(.weight, s.w))).foregroundStyle(ShotSeries.weight.color) }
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
                // A tap reads that moment; touch and hold, then drag, scrubs. Done with UIKit recognizers: a plain swipe fails
                // them at once, so the page keeps scrolling. While zoomed the chart's own horizontal scroll owns the touch.
                if window == 0 {
                    ScrubTouchView { x in
                        guard let frame = proxy.plotFrame else { return }
                        if let t: Double = proxy.value(atX: x - geo[frame].origin.x) { shown = t }
                    }
                }
            }
        }
        .chartXAxisLabel { Text("seconds · left: bar, ml/s · right: g").lineLimit(2).minimumScaleFactor(0.6) }
        .chartLegend(.hidden)
        .chartYScale(domain: 0...Self.top)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 3, 6, 9, 12]) { v in
                AxisGridLine().foregroundStyle(Theme.border)
                AxisValueLabel { if let d = v.as(Double.self) { Text(String(format: "%.0f", d)).foregroundStyle(ShotSeries.pressure.color) } }
            }
            AxisMarks(position: .trailing, values: [0, 3, 6, 9, 12]) { v in
                AxisValueLabel { if let d = v.as(Double.self) { Text(String(format: "%.0f", d / Self.top * weightMax)).foregroundStyle(ShotSeries.weight.color) } }
            }
        }
        .chartXAxis { AxisMarks { _ in AxisGridLine().foregroundStyle(Theme.border); AxisValueLabel().foregroundStyle(Theme.textTertiary) } }
        .frame(height: height)
        .accessibilityLabel("Shot graph")
        .onAppear { startPulse() }
        .onChange(of: reduceMotion) { _, _ in startPulse() }
        .onChange(of: live) { _, _ in startPulse() }
        if zoomable, window > 0 {
            base.chartScrollableAxes(.horizontal).chartXVisibleDomain(length: window)
        } else {
            base
        }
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

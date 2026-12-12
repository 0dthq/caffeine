import SwiftUI
import Charts
import CaffeineKit

/// One line on the shot graph. Pressure and flow are scaled to share the weight axis, as before; the readout shows the real values.
enum ShotSeries: String, CaseIterable, Identifiable {
    case weight = "Weight", yield = "Yield", flow = "Flow", pressure = "Pressure", temperature = "Temp"
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .weight: return Theme.accent
        case .yield: return Theme.textSecondary
        case .flow: return Theme.color(ThemeTokens.away)
        case .pressure: return Theme.estimate
        case .temperature: return Theme.critical
        }
    }
    var scale: Double {
        switch self {
        case .yield, .flow: return 10
        case .pressure: return 5
        default: return 1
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
    @State private var window: Double = 0
    @State private var selected: Double?
    @State private var hidden: Set<ShotSeries> = []

    init(samples: [ShotSample], zoomable: Bool = false, height: CGFloat = 260, initialSelection: Double? = nil) {
        self.samples = samples; self.zoomable = zoomable; self.height = height; self.initialSelection = initialSelection
        _selected = State(initialValue: initialSelection)
    }

    private struct Point: Identifiable {
        let id: Int
        let t: Double
        let value: Double
        let series: ShotSeries
    }

    private var thin: [ShotSample] { downsample(samples, limit: 300) }

    private var points: [Point] {
        let thin = thin
        var out: [Point] = []
        let yield = YieldRate.series(thin)
        for (i, s) in thin.enumerated() {
            out.append(Point(id: i * 5, t: s.t, value: yield[i] * ShotSeries.yield.scale, series: .yield))
            out.append(Point(id: i * 5 + 1, t: s.t, value: s.w, series: .weight))
            if let f = s.f { out.append(Point(id: i * 5 + 2, t: s.t, value: f * ShotSeries.flow.scale, series: .flow)) }
            if let p = s.p { out.append(Point(id: i * 5 + 3, t: s.t, value: p * ShotSeries.pressure.scale, series: .pressure)) }
            if let c = s.temp { out.append(Point(id: i * 5 + 4, t: s.t, value: c, series: .temperature)) }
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
        guard let t = selected else { return nil }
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

    @ViewBuilder private var readout: some View {
        if let s = selectedSample {
            ShotReadout(sample: s)
        } else {
            Text("Touch and drag the graph to read a moment").themeText(.subline).frame(maxWidth: .infinity, alignment: .center)
        }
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
                .accessibilityLabel("\(series.rawValue), \(off ? "hidden" : "shown")")
            }
        }
    }

    @ViewBuilder private var chart: some View {
        let base = Chart {
            ForEach(points) { p in
                LineMark(x: .value("Seconds", p.t), y: .value("Value", p.value), series: .value("Series", p.series.rawValue))
                    .foregroundStyle(p.series.color)
                    .lineStyle(StrokeStyle(lineWidth: p.series == .weight ? 3 : 2, dash: p.series == .temperature ? [4, 3] : []))
                    .interpolationMethod(.monotone)
            }
            if let s = selectedSample {
                RuleMark(x: .value("Selected", s.t))
                    .foregroundStyle(Theme.textPrimary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                if !hidden.contains(.weight) { PointMark(x: .value("Seconds", s.t), y: .value("Value", s.w)).foregroundStyle(ShotSeries.weight.color) }
                if !hidden.contains(.pressure), let p = s.p {
                    PointMark(x: .value("Seconds", s.t), y: .value("Value", p * ShotSeries.pressure.scale)).foregroundStyle(ShotSeries.pressure.color)
                }
                if !hidden.contains(.flow), let f = s.f {
                    PointMark(x: .value("Seconds", s.t), y: .value("Value", f * ShotSeries.flow.scale)).foregroundStyle(ShotSeries.flow.color)
                }
            }
        }
        .chartXSelection(value: $selected)
        .chartXAxisLabel("seconds")
        .chartLegend(.hidden)
        .chartYAxis { AxisMarks(position: .trailing) { _ in AxisGridLine().foregroundStyle(Theme.border); AxisValueLabel().foregroundStyle(Theme.textTertiary) } }
        .chartXAxis { AxisMarks { _ in AxisGridLine().foregroundStyle(Theme.border); AxisValueLabel().foregroundStyle(Theme.textTertiary) } }
        .frame(height: height)
        .accessibilityLabel("Shot graph")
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
        HStack(spacing: 2 * Theme.unit) {
            ThemeMetricTile(label: "Time", value: String(format: "%.0f", metrics.duration), unit: "s")
            ThemeMetricTile(label: "Out", value: String(format: "%.1f", metrics.finalWeight), unit: "g")
            if let r = metrics.ratio(dose: dose) { ThemeMetricTile(label: "Ratio", value: String(format: "1:%.1f", r)) }
            if let p = metrics.peakPressure { ThemeMetricTile(label: "Peak", value: String(format: "%.1f", p), unit: "bar") }
        }
    }
}

/// The shot's curve for lists: weight with pressure behind it, big enough to read the shape.
struct Sparkline: View {
    let samples: [ShotSample]

    var body: some View {
        let thin = downsample(samples, limit: 60)
        Chart {
            ForEach(Array(thin.enumerated()), id: \.offset) { _, s in
                LineMark(x: .value("t", s.t), y: .value("g", s.w), series: .value("s", "w"))
                    .foregroundStyle(ShotSeries.weight.color).lineStyle(StrokeStyle(lineWidth: 2.5)).interpolationMethod(.monotone)
            }
            ForEach(Array(thin.enumerated()), id: \.offset) { _, s in
                if let p = s.p {
                    LineMark(x: .value("t", s.t), y: .value("g", p * ShotSeries.pressure.scale), series: .value("s", "p"))
                        .foregroundStyle(ShotSeries.pressure.color.opacity(0.8)).lineStyle(StrokeStyle(lineWidth: 1.5)).interpolationMethod(.monotone)
                }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityHidden(true)
    }
}

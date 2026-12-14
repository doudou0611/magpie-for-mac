import SwiftUI

// Keep the price, cache choice, locale, time range and bucket definitions
// in one place, in Magpie. Only formatted numbers and plot geometry cross.
struct UsageDisplay: Decodable, Equatable {
    struct Metric: Decodable, Equatable, Identifiable {
        let id, kind, label, value: String
        let x, y, w, h: CGFloat
        let pick, compact: Bool

        var icon: String {
            switch kind {
            case "cache": return "externaldrive"
            case "reasoning": return "lightbulb"
            case "calls": return "arrow.left.arrow.right"
            case "cost": return "creditcard"
            case "speed": return "speedometer"
            default: return "square.stack.3d.up"
            }
        }
        func color(_ page: Page) -> Color {
            if page.monochrome { return page.tint }
            switch kind {
            case "cache": return page.dark ? .mint : Color(red: 0, green: 0.49, blue: 0.46)
            case "reasoning": return page.dark ? .orange : Color(red: 0.73, green: 0.39, blue: 0)
            case "calls": return .blue
            case "cost": return .green
            default: return page.tint
            }
        }
    }
    struct Plot: Decodable, Equatable {
        struct Sample: Decodable, Equatable {
            let input, output: CGFloat
        }
        let x, y, w, h: CGFloat
        let bars: [Sample]
    }
    let metrics: [Metric]
    let plot: Plot?
}

struct UsageSummary: View {
    let display: UsageDisplay
    let page: Page

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(display.metrics) { item in
                let color = item.color(page)
                let small = item.compact || item.w < 136
                VStack(alignment: .leading, spacing: item.compact ? 3 : 6) {
                    HStack(spacing: 5) {
                        if !item.compact || item.w >= 94 {
                            Image(systemName: item.icon).foregroundColor(color)
                                .font(.system(size: small ? 11 : 13, weight: .semibold))
                        }
                        Text(verbatim: item.label)
                            .font(.system(size: small ? 11 : 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        if item.pick {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(verbatim: item.value)
                        .font(.system(size: item.compact ? 17 : small ? 22 : 26, weight: .semibold, design: .rounded))
                        .monospacedDigit().foregroundColor(item.kind == "cost" ? color : .primary)
                }
                .lineLimit(1).minimumScaleFactor(0.72)
                .frame(width: item.w, height: item.h, alignment: .leading)
                .position(x: item.x + item.w / 2, y: item.y + item.h / 2)
            }
            if let plot = display.plot {
                UsagePlot(plot: plot, page: page)
                    .frame(width: plot.w, height: plot.h + 26)
                    .position(x: plot.x + plot.w / 2, y: plot.y + plot.h / 2 - 13)
            }
        }
        // WebKit keeps the original per-bucket titles, accessible text,
        // keyboard focus and the interactive cache picker under this graph.
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct UsagePlot: View {
    let plot: UsageDisplay.Plot
    let page: Page

    private var legend: (String, String) {
        switch page.lang {
        case "zh-CN": return ("输入", "输出")
        case "zh-TW": return ("輸入", "輸出")
        case "de-DE": return ("Eingabe", "Ausgabe")
        case "ja-JP": return ("入力", "出力")
        default: return ("Input", "Output")
        }
    }

    var body: some View {
        let input = page.tint.opacity(page.dark ? 0.67 : 0.55)
        let output = page.monochrome ? page.tint : Color(red: 0.01, green: 0.68, blue: 0.6)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(input).frame(width: 8, height: 8)
                Text(verbatim: legend.0)
                Circle().fill(output).frame(width: 8, height: 8).padding(.leading, 9)
                Text(verbatim: legend.1)
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .frame(height: 26, alignment: .top)
            Canvas { context, size in
                let stride = (size.width + 3) / CGFloat(plot.bars.count)
                let width = max(1, min(54, stride - 3))
                let base = size.height - 1
                for (i, sample) in plot.bars.enumerated() {
                    let height = base * (sample.input + sample.output)
                    guard height > 0 else { continue }
                    let left = CGFloat(i) * stride + (stride - 3 - width) / 2
                    let rect = CGRect(x: left, y: base - height, width: width, height: height)
                    let radius = min(5, width / 3, height / 2)
                    context.drawLayer { layer in
                        var path = Path(roundedRect: rect, cornerRadius: radius)
                        path.addRect(CGRect(x: left, y: base - radius, width: width, height: radius))
                        layer.clip(to: path)
                        layer.fill(Path(rect), with: .linearGradient(Gradient(colors: [input, input.opacity(0.63)]),
                            startPoint: CGPoint(x: left, y: rect.minY), endPoint: CGPoint(x: left, y: base)))
                        if sample.output > 0 {
                            let top = CGRect(x: left, y: rect.minY, width: width, height: sample.output * base)
                            layer.fill(Path(top), with: .color(output))
                        }
                    }
                }
            }
        }
    }
}

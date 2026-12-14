import SwiftUI

// The same outline and cuts are also referenced by the page's loading
// skeletons, plugin README and route diagrams. Never move their SVG defs.
enum Bird {
    static let images: [NSImage] = birdLayers.compactMap { svg in
        guard let icon = NSImage(data: Data(svg.utf8)) else { return nil }
        icon.isTemplate = true
        return icon
    }

    // Turn app.css's piecewise cubic-bezier(.3,0,.3,1) into the rotation
    // at the current frame. Missed frames shouldn't lengthen the animation.
    static func angle(_ progress: Double, _ frames: [(Double,Double)]) -> Angle {
        guard let i = frames.firstIndex(where: { $0.0 >= progress }), i > 0 else { return .zero }
        let (start, a) = frames[i-1], (end, b) = frames[i]
        let x = (progress - start) / (end - start)
        var lo = 0.0, hi = 1.0
        for _ in 0..<12 {
            let t = (lo + hi) / 2
            if 0.9 * t * (1 - t) + t*t*t < x { lo = t } else { hi = t }
        }
        let t = (lo + hi) / 2
        return .degrees(a + (b - a) * t*t * (3 - 2*t))
    }
    static let tail: [(Double,Double)] = [(0,0),(18,16),(36,-7),(54,9),(72,-3),(86,2),(100,0)]
    static let wing: [(Double,Double)] = [(0,0),(12,10),(26,-3),(40,8),(56,-2),(72,3),(100,0)]
    static let body: [(Double,Double)] = [(0,0),(18,-4),(40,2),(62,-1),(100,0)]
}

struct Wordmark: View {
    let still: Bool
    var compact = false
    @State private var started: Date?

    private func wag() {
        if !still, started == nil, Bird.images.count == 4 { started = Date() }
    }

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if let started, !still {
                    TimelineView(.animation) { tick in
                        let progress = tick.date.timeIntervalSince(started) / 0.009
                        ZStack {
                            layer(1)
                            layer(2).rotationEffect(Bird.angle(progress, Bird.tail),
                                                    anchor: UnitPoint(x: 14/44, y: 22/44))
                            layer(3).rotationEffect(Bird.angle(progress, Bird.wing),
                                                    anchor: UnitPoint(x: 30/44, y: 19.8/44))
                        }
                        .rotationEffect(Bird.angle(progress, Bird.body), anchor: UnitPoint(x: 26/44, y: 38/44))
                    }
                } else if !Bird.images.isEmpty {
                    layer(0)
                }
            }
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
            if !compact {
                Text(verbatim: "magpie").font(.system(size: 16, weight: .semibold, design: .rounded))
                    .lineLimit(1).fixedSize()
            }
        }
        .contentShape(Rectangle())
        .onHover { if $0 { wag() } }
        .task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            if !Task.isCancelled { wag() }
        }
        .task(id: started) {
            guard started != nil else { return }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if !Task.isCancelled { started = nil }
        }
        .onChange(of: still) { if $0 { started = nil } }
    }

    private func layer(_ index: Int) -> some View {
        Image(nsImage: Bird.images[index]).resizable().interpolation(.high)
    }
}

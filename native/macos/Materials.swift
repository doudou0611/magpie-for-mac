import SwiftUI

enum Finish: String, CaseIterable {
    case frosted, liquid

    static let key = "magpie.mac.windowMaterial"
    #if MAC_CHECK
    static let suite = "MagpiePreview." + UUID().uuidString
    static let store = UserDefaults(suiteName: suite)!
    #else
    static let store = UserDefaults.standard
    #endif
    static let available: Bool = {
        if #available(macOS 26, *) { return true }
        return false
    }()

    var liquid: Bool { self == .liquid && Self.available }
    static var initial: Self { available ? .liquid : .frosted }
}

struct MaterialMenu: View {
    let page: Page
    @AppStorage(Finish.key, store: Finish.store) private var finish = Finish.initial

    private var words: (title: String, frosted: String, liquid: String) {
        switch page.lang {
        case "zh-CN": return ("窗口材质", "磨砂玻璃", "液态玻璃")
        case "zh-TW": return ("視窗材質", "霧面玻璃", "液態玻璃")
        case "ja-JP": return ("ウインドウの素材", "すりガラス", "Liquid Glass")
        case "de-DE": return ("Fenstermaterial", "Milchglas", "Liquid Glass")
        default: return ("Window material", "Frosted glass", "Liquid Glass")
        }
    }

    var body: some View {
        Menu {
            Picker(words.title, selection: $finish) {
                Text(words.frosted).tag(Finish.frosted)
                Text(words.liquid).tag(Finish.liquid)
            }.pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "square.on.square")
                if page.limit - page.left - page.leadingActions > 265 {
                    Text(finish.liquid ? words.liquid : words.frosted)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10).frame(height: 28)
            .glass(radius: 14, interactive: true)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(words.title)
        .accessibilityLabel(words.title)
        .accessibilityValue(finish.liquid ? words.liquid : words.frosted)
    }
}

private struct Surface: ViewModifier {
    let radius: CGFloat
    let tint: Color?
    let interactive: Bool
    @AppStorage(Finish.key, store: Finish.store) private var finish = Finish.initial
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26, *), finish.liquid && !solid {
            content.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            content.background {
                shape.fill(solid ? AnyShapeStyle(Color(nsColor: .controlBackgroundColor)) : AnyShapeStyle(.thinMaterial))
                    .overlay(shape.fill(tint ?? .clear))
                    .overlay(shape.strokeBorder(Color.white.opacity(scheme == .dark ? 0.12 : 0.54), lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.055), radius: 6, y: 2)
            }
        }
    }
}

extension View {
    func glass(radius: CGFloat = 16, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(Surface(radius: radius, tint: tint, interactive: interactive))
    }
}

// Pane geometry belongs to the scrolling page. A plugin still owns its
// contents and hit targets, including text selection and drag handles.
struct Surfaces: Decodable, Equatable {
    struct Pane: Decodable, Identifiable, Equatable {
        let id: String
        let metric: Bool
        let x, y, w, h: CGFloat
    }
    let top, bottom, width: CGFloat
    let panes: [Pane]
    let fields: [PageControl]
    let usage: UsageDisplay?
}

struct CanvasBackground: View {
    @ObservedObject var session: Presentation
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        GeometryReader { area in
            if let page = session.page {
                ZStack(alignment: .topLeading) {
                    if !solid {
                        // A little of the chosen accent stays in the glass on
                        // a plain desktop too. The wallpaper stays in WebKit.
                        LinearGradient(colors: [
                            page.tint.opacity(page.dark ? 0.18 : 0.12), .clear,
                            Color.cyan.opacity(page.dark ? 0.055 : 0.075)
                        ], startPoint: .topLeading, endPoint: .bottomTrailing)
                        RadialGradient(colors: [.cyan.opacity(0.12), .clear],
                                       center: .topTrailing, startRadius: 0, endRadius: area.size.width * 0.68)
                        if let surfaces = session.surfaces, surfaces.width > 0 {
                            panes(surfaces, scale: area.size.width / surfaces.width)
                        }
                    }
                }
                .environment(\.colorScheme, page.dark ? .dark : .light)
                .frame(width: area.size.width, height: area.size.height, alignment: .topLeading)
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func panes(_ layout: Surfaces, scale: CGFloat) -> some View {
        let height = max(0, layout.bottom - layout.top) * scale
        return ZStack(alignment: .topLeading) {
            ForEach(layout.panes) { p in
                let radius = 17 * scale
                let plate = RoundedRectangle(cornerRadius: radius, style: .continuous)
                plate.fill(LinearGradient(colors: [
                    Color.white.opacity(p.metric ? 0.18 : 0.09), .clear
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: p.w * scale, height: p.h * scale)
                    .glass(radius: radius)
                    .position(x: (p.x + p.w / 2) * scale, y: (p.y - layout.top + p.h / 2) * scale)
            }
        }
        .frame(width: layout.width * scale, height: height, alignment: .topLeading)
        .clipped()
        .offset(y: layout.top * scale)
    }
}

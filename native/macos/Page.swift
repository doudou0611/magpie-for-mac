import SwiftUI

struct Choice: Decodable, Identifiable, Equatable {
    let id, kind, label, symbol, help, count: String
    let selected, badge, disabled, busy, off: Bool
    let expanded: Bool?

    var icon: String {
        switch symbol {
        case "agents": return "terminal"
        case "sessions": return "bubble.left.and.bubble.right"
        case "library": return "books.vertical"
        case "artifacts", "art": return "doc.richtext"
        case "providers": return "key.horizontal"
        case "routing": return "arrow.triangle.branch"
        case "groups": return "square.grid.2x2"
        case "gateway": return "server.rack"
        case "usage", "stats": return "chart.bar"
        case "masking": return "shield.lefthalf.filled"
        case "plugins": return "puzzlepiece.extension"
        case "prefs": return "gearshape"
        case "find": return "magnifyingglass"
        case "sync": return "arrow.clockwise"
        case "pin": return selected ? "pin.fill" : "pin"
        case "open", "openMain": return "arrow.up.right.square"
        case "sideToggle": return "sidebar.left"
        case "update": return "arrow.up.circle.fill"
        case "updateHide": return "xmark"
        case "navBack": return "chevron.left"
        case "usage-usage": return "square.grid.2x2"
        case "usage-requests": return "list.bullet.rectangle"
        case "usage-sessions": return "bubble.left.and.bubble.right"
        case "usage-context": return "text.alignleft"
        case "setTab-general": return "slider.horizontal.3"
        case "setTab-network": return "network"
        case "setTab-models": return "cpu"
        case "setTab-privacy": return "hand.raised"
        case "setTab-usage": return "gauge"
        case "setTab-otel": return "waveform.path.ecg"
        case "setTab-sync": return "arrow.triangle.2.circlepath"
        case "setTab-about": return "info.circle"
        default: return kind == "tab" ? "circle.fill" : "puzzlepiece"
        }
    }
}

struct Page: Decodable {
    let panel, covered, dark, still, general, monochrome: Bool
    let width, zoom, sidebar, header, tabs, tools, limit: CGFloat
    let page, title, lang, accent, font, focus: String
    let actions, items: [Choice]
    let back, parent, toggle: Choice?

    var tint: Color {
        guard accent.count == 7, accent.first == "#", let hex = Int(accent.dropFirst(), radix: 16)
        else { return .accentColor }
        return Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    var materialMenu: Bool { general && Finish.available }
    var scale: CGFloat { max(0.5, min(zoom, 3)) }
    var left: CGFloat { panel ? 12 : sidebar > 0 ? sidebar + 18 : 94 / scale }
    var leadingActions: CGFloat { (toggle != nil && sidebar == 0 ? 36 : 0) + (back != nil ? 36 : 0) }
    var compactBird: Bool { !panel && sidebar == 0 && limit - left - leadingActions > 115 }
    var actionWidth: CGFloat { max(tools, 12 + 34 * CGFloat(actions.count)) }

    func hit(x: CGFloat, y: CGFloat, width: CGFloat) -> Bool {
        let x = x / scale, y = y / scale
        if sidebar > 0 && x < sidebar - 4 {
            return y >= header || x > sidebar - 48
        }
        if y >= header { return y < header + tabs && tabs > 0 }
        if panel && x < left + 100 { return true }
        if x >= width / scale - actionWidth { return true }
        if (parent != nil || materialMenu) && x >= left && x < limit { return true }
        return x >= left && x < left + leadingActions + (compactBird ? 30 : 0)
    }
}

import SwiftUI

struct MacWindow: View {
    @ObservedObject var session: Presentation

    var body: some View {
        GeometryReader { area in
            if let page = session.page {
                let scale = page.scale
                HStack(alignment: .top, spacing: 0) {
                    if page.sidebar > 0 {
                        Sidebar(page: page, press: session.activate)
                            .frame(width: page.sidebar)
                    }
                    VStack(spacing: 0) {
                        WindowBar(page: page, press: session.activate)
                            .frame(height: page.header)
                        if page.tabs > 0 {
                            TabStrip(page: page, press: session.activate)
                                .frame(height: page.tabs)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: area.size.width / scale, height: area.size.height / scale, alignment: .topLeading)
                .overlay(alignment: .topLeading) {
                    if !page.covered, let surfaces = session.surfaces, surfaces.width == page.width {
                        if let usage = surfaces.usage {
                            UsageSummary(display: usage, page: page)
                        }
                        PageControls(fields: surfaces.fields, page: page, press: session.press)
                    }
                }
                .environment(\.colorScheme, page.dark ? .dark : .light)
                .transaction { if page.still { $0.disablesAnimations = true } }
                .tint(page.tint)
                .scaleEffect(scale, anchor: .topLeading)
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    func choiceStyle(_ item: Choice, page: Page) -> some View {
        buttonStyle(.plain)
            .disabled(item.disabled)
            .help(item.help.isEmpty ? item.label : item.help)
            .accessibilityLabel(Text(verbatim: item.label))
            .accessibilityAddTraits(item.selected ? .isSelected : [])
            .overlay(RoundedRectangle(cornerRadius: 9)
                .strokeBorder(page.focus == item.id ? page.tint : .clear, lineWidth: 2))
    }
}

private struct ToolButton: View {
    let item: Choice
    let page: Page
    let press: (Choice) -> Void
    @State private var hover = false

    var body: some View {
        Button { press(item) } label: {
            Group {
                if item.busy {
                    ProgressView().controlSize(.small).scaleEffect(0.8)
                } else {
                    Image(systemName: item.icon)
                        .font(.system(size: item.symbol == "updateHide" ? 10 : 14, weight: .medium))
                }
            }
            .frame(width: item.symbol == "updateHide" ? 19 : 30, height: 30)
            .foregroundColor(item.selected || item.symbol == "update" ? page.tint : .primary)
            .background(Circle().fill(.primary.opacity(hover ? 0.09 : 0)))
            .contentShape(Rectangle())
        }
        .choiceStyle(item, page: page)
        .onHover { hover = $0 }
    }
}

private struct WindowBar: View {
    let page: Page
    let press: (Choice) -> Void

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                if page.sidebar == 0, let toggle = page.toggle {
                    ToolButton(item: toggle, page: page, press: press)
                }
                if let back = page.back { ToolButton(item: back, page: page, press: press) }
                if page.panel {
                    Wordmark(still: page.still)
                } else {
                    if page.compactBird {
                        Wordmark(still: page.still, compact: true)
                    }
                    if let parent = page.parent {
                        Button(parent.label) { press(parent) }
                            .choiceStyle(parent, page: page)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    Text(verbatim: page.title.isEmpty ? page.items.first(where: { $0.selected })?.label ?? "magpie" : page.title)
                        .font(.system(size: 18, weight: .semibold)).lineLimit(1)
                        .truncationMode(.tail)
                    if page.materialMenu {
                        MaterialMenu(page: page).padding(.leading, 6).layoutPriority(1)
                    }
                }
            }
            .frame(maxWidth: max(0, page.limit - page.left - 7), alignment: .leading)
            .padding(.leading, page.left - page.sidebar)
            Spacer(minLength: 0)
            if !page.actions.isEmpty {
                HStack(spacing: 3) {
                    ForEach(page.actions) { item in
                        ToolButton(item: item, page: page, press: press)
                    }
                }
                .padding(.horizontal, 3).padding(.vertical, 2)
                .glass(radius: 18, interactive: true)
                .padding(.trailing, page.panel ? 9 : 12)
                .frame(width: page.actionWidth, alignment: .trailing)
            }
        }
    }
}

private struct Sidebar: View {
    let page: Page
    let press: (Choice) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if let toggle = page.toggle {
                    ToolButton(item: toggle, page: page, press: press)
                }
            }
            .padding(.trailing, 13)
            .frame(height: page.header)
            HStack {
                Wordmark(still: page.still)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 19).padding(.bottom, 10)
            ScrollViewReader { scroll in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(page.items.filter { $0.kind != "gateway" && $0.symbol != "prefs" }) { item in
                            SidebarItem(item: item, page: page, press: press).id(item.id)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }
                .onChange(of: page.items.last(where: { $0.selected })?.id) { id in
                    if let id { scroll.scrollTo(id) }
                }
            }
            if let settings = page.items.first(where: { $0.symbol == "prefs" }) {
                SidebarItem(item: settings, page: page, press: press)
                    .padding(.horizontal, 10).padding(.top, 5).padding(.bottom, 4)
            }
            if let gateway = page.items.first(where: { $0.kind == "gateway" }) {
                Button { press(gateway) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: gateway.off ? "pause.circle" : "checkmark.circle.fill")
                            .foregroundStyle(gateway.off ? Color.secondary : .green)
                        Text(verbatim: gateway.label).lineLimit(1).truncationMode(.middle)
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10).frame(height: 34)
                    .background(.primary.opacity(0.045), in: Capsule())
                    .contentShape(Capsule())
                }
                .choiceStyle(gateway, page: page).padding(.horizontal, 10).padding(.bottom, 10)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.clear).glass(radius: 20).padding(5)
        }
    }
}

private struct SidebarItem: View {
    let item: Choice
    let page: Page
    let press: (Choice) -> Void
    @State private var hover = false

    var body: some View {
        let child = item.kind == "tab"
        let heading = item.kind == "heading" || item.kind == "section"
        if heading {
            HStack(spacing: 4) {
                Text(verbatim: item.label).font(.system(size: 11, weight: .semibold))
                if let expanded = item.expanded {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .opacity(expanded && !hover ? 0 : 1)
                }
            }
            .foregroundStyle(.secondary).padding(.leading, item.kind == "section" ? 32 : 11)
            .padding(.top, 9).padding(.bottom, 3)
            .contentShape(Rectangle()).onHover { hover = $0 }
            .onTapGesture { press(item) }
            .accessibilityAddTraits(.isHeader)
        } else {
            Button { press(item) } label: {
                HStack(spacing: child ? 6 : 9) {
                    let small = item.icon == "circle.fill"
                    Image(systemName: item.icon)
                        .font(.system(size: small ? 4 : child ? 12 : 15, weight: .medium))
                        .frame(width: child ? 14 : 19)
                        .foregroundColor(item.selected ? page.tint : child ? .secondary : .primary)
                    Text(verbatim: item.label)
                        .font(page.font.isEmpty ? .system(size: child ? 12.5 : 13.5) : .custom(page.font, size: child ? 12.5 : 13.5))
                        .fontWeight(item.selected ? .semibold : .medium).lineLimit(1)
                    Spacer(minLength: 0)
                    if !item.count.isEmpty {
                        Text(verbatim: item.count).font(.caption).lineLimit(1)
                            .padding(.horizontal, 5).background(.primary.opacity(0.06), in: Capsule())
                    } else if item.badge { Circle().fill(page.tint).frame(width: 6, height: 6) }
                    if let expanded = item.expanded {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10).frame(height: child ? 28 : 34)
                .foregroundColor(item.selected ? page.tint : .primary)
                .background(item.selected ? page.tint.opacity(child ? 0.10 : 0.16) :
                    Color.primary.opacity(hover ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
            }
            .choiceStyle(item, page: page)
            .padding(.leading, child ? 19 : 0)
            .onHover { hover = $0 }
        }
    }
}

private struct TabStrip: View {
    let page: Page
    let press: (Choice) -> Void
    @Namespace private var nativeStrip

    var body: some View {
        let routes = page.items.filter { $0.kind == "route" }
        let words = page.panel || page.width > CGFloat(routes.count) * 105
        let wideSelection = !words && page.width > CGFloat(routes.count) * 42 + 96
        HStack(spacing: 2) {
            ForEach(routes) { item in
                Button { press(item) } label: {
                    HStack(spacing: 4) {
                        if !page.panel {
                            Image(systemName: item.icon).font(.system(size: 14, weight: .medium))
                        }
                        if words || (wideSelection && item.selected) {
                            Text(verbatim: item.label).font(.system(size: 12, weight: item.selected ? .semibold : .medium))
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        if !item.count.isEmpty { Text(verbatim: item.count).font(.caption).foregroundStyle(.secondary) }
                        if item.badge { Circle().fill(page.tint).frame(width: 5, height: 5) }
                    }
                    .foregroundColor(item.selected ? page.tint : .primary)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 28)
                    .background {
                        if item.selected {
                            Capsule().fill(page.tint.opacity(0.14))
                                .matchedGeometryEffect(id: "activeTab", in: nativeStrip)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .choiceStyle(item, page: page)
                .frame(minWidth: wideSelection && item.selected ? 104 : 0)
            }
        }
        .animation(page.still ? nil : .easeInOut(duration: 0.2), value: routes.first(where: { $0.selected })?.id)
        .padding(3).glass(radius: 18, interactive: true)
        .padding(.horizontal, 13)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

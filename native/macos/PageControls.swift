import SwiftUI

// A control is mounted only when its full frame is visible. The original
// control stays in the page's tab order and takes over for keyboard focus,
// dragging, menus, sheets, scrolling and custom rich labels.
struct PageControl: Decodable, Identifiable, Equatable {
    let id, kind, label, help: String
    let x, y, w, h: CGFloat
    let selected: Bool
    let options: [Option]

    struct Option: Decodable, Identifiable, Equatable {
        let id, label: String
        let width: CGFloat
        let selected: Bool
    }

    var frame: CGRect { CGRect(x: x, y: y, width: w, height: h) }
}

struct PageControls: View {
    let fields: [PageControl]
    let page: Page
    let press: (String) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(fields) { field in
                Group {
                    switch field.kind {
                    case "switch":
                        Toggle(isOn: Binding(get: { field.selected }, set: { _ in press(field.id) })) {
                            Text(verbatim: field.label)
                        }
                        .toggleStyle(.switch).controlSize(.small).labelsHidden()
                        .help(field.help.isEmpty ? field.label : field.help)
                    case "manage":
                        Button { press(field.id) } label: {
                            Label(field.label, systemImage: "list.bullet")
                                .font(.system(size: 12, weight: .medium)).lineLimit(1)
                        }
                        .buttonStyle(.plain).foregroundStyle(page.tint)
                    default:
                        Segments(field: field, page: page, press: press)
                    }
                }
                .frame(width: field.w, height: field.h)
                .position(x: field.x + field.w / 2, y: field.y + field.h / 2)
            }
        }
    }
}

private struct Segments: View {
    let field: PageControl
    let page: Page
    let press: (String) -> Void
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 0) {
            ForEach(field.options) { option in
                Button { press(option.id) } label: {
                    Text(verbatim: option.label)
                        .font(.system(size: 12, weight: option.selected ? .semibold : .regular))
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .foregroundColor(option.selected ? page.tint : .secondary)
                        .frame(width: option.width, height: max(18,field.h - 4))
                        .background {
                            if option.selected {
                                Color.clear.glass(radius: field.h / 2, tint: page.tint.opacity(0.09), interactive: true)
                                    .matchedGeometryEffect(id: "choice", in: selection)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option.selected ? .isSelected : [])
            }
        }
        .frame(width: field.w, height: field.h)
        .background(Color.primary.opacity(0.055), in: Capsule())
        .animation(page.still ? nil : .easeOut(duration: 0.18), value: field.options)
    }
}

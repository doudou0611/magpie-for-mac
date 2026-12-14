import AppKit
import SwiftUI
import WebKit

@_silgen_name("ClearPage") private func clearPage(_ view: WKWebView) -> Bool

@_cdecl("StartMagpieViews")
@MainActor func startMagpieViews() {
    Windows.shared.start()
}

@MainActor
private final class Windows: NSObject {
    static let shared = Windows()
    private let known = NSHashTable<WKWebView>.weakObjects()

    func start() {
        for event in [NSWindow.didBecomeKeyNotification, NSWindow.didChangeOcclusionStateNotification,
                      NSWindow.didUpdateNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(changed), name: event, object: nil)
        }
        for window in NSApp.windows { attach(window) }
    }

    @objc private func changed(_ note: Notification) {
        if let window = note.object as? NSWindow { attach(window) }
    }

    private func attach(_ window: NSWindow) {
        guard let root = window.contentView else { return }
        for view in root.subviews.compactMap({ $0 as? WKWebView }) {
            if known.contains(view) {
                (objc_getAssociatedObject(view, &Presentation.key) as? Presentation)?.updatePanelTint()
                continue
            }
            known.add(view)
            let session = Presentation(web: view)
            // Live exactly as long as this webview. Lightweight mode may
            // release and recreate either window, without restarting the app.
            objc_setAssociatedObject(view, &Presentation.key, session, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            session.observe()
        }
    }
}

@MainActor
final class Presentation: NSObject, ObservableObject, WKScriptMessageHandler {
    fileprivate static var key: UInt8 = 0
    #if MAC_CHECK
    static func attached(to web: WKWebView) -> Presentation? {
        objc_getAssociatedObject(web, &key) as? Presentation
    }
    #endif
    private static let world = WKContentWorld.world(name: "MagpiePresentation")
    private weak var web: WKWebView?
    private weak var layerView: ChromeView?
    private weak var canvas: NSHostingView<CanvasBackground>?
    private weak var backdrop: NSVisualEffectView?
    private var observation: NSKeyValueObservation?
    @Published private(set) var page: Page?
    @Published private(set) var surfaces: Surfaces?
    private var applied = false

    init(web: WKWebView) { self.web = web }

    func observe() {
        observation = web?.observe(\.isLoading, options: [.initial, .new]) { [weak self] view, _ in
            Task { @MainActor in self?.documentChanged() }
        }
    }

    private func local(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == "wails" && url.host == "localhost" && url.path == "/"
    }

    private func documentChanged() {
        guard let web else { return }
        if web.isLoading {
            layerView?.isHidden = true
            return
        }
        guard local(web.url) else {
            layerView?.isHidden = true
            backdrop?.isHidden = true
            canvas?.isHidden = true
            return
        }
        if !applied {
            let controller = web.configuration.userContentController
            controller.add(self, contentWorld: Self.world, name: "presentation")
            applied = true
        }
        web.callAsyncJavaScript(bridgeSource, arguments: ["sheet": glassSource],
                                in: nil, in: Self.world) { result in
            if case let .failure(error) = result { NSLog("magpie layout: %@", error.localizedDescription) }
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let web, message.webView === web, message.frameInfo.isMainFrame, local(web.url),
              let json = message.body as? String, let data = json.data(using: .utf8),
              let parent = web.superview, web.window != nil else { return }
        if let layout = try? JSONDecoder().decode(Surfaces.self, from: data) {
            if layout != surfaces { surfaces = layout }
            return
        }
        guard let next = try? JSONDecoder().decode(Page.self, from: data) else { return }
        if layerView == nil {
            let effect = NSVisualEffectView(frame: web.frame)
            effect.autoresizingMask = [.width, .height]
            effect.blendingMode = .behindWindow
            effect.material = next.panel ? .popover : .sidebar
            effect.state = .active
            if clearPage(web) {
                web.underPageBackgroundColor = .clear
                parent.addSubview(effect, positioned: .below, relativeTo: web)
                backdrop = effect
                let background = NSHostingView(rootView: CanvasBackground(session: self))
                background.frame = web.frame
                background.autoresizingMask = [.width, .height]
                if #available(macOS 13, *) { background.sizingOptions = [] }
                parent.addSubview(background, positioned: .below, relativeTo: web)
                canvas = background
            }
            let chrome = ChromeView(rootView: MacWindow(session: self))
            chrome.frame = web.frame
            chrome.autoresizingMask = [.width, .height]
            if #available(macOS 13, *) { chrome.sizingOptions = [] }
            parent.addSubview(chrome, positioned: .above, relativeTo: web)
            layerView = chrome
        }
        if page == nil || layerView?.isHidden == true {
            web.callAsyncJavaScript("window.macLayout.mount(clear)", arguments: ["clear": backdrop != nil],
                                    in: nil, in: Self.world, completionHandler: nil)
        }
        guard let layerView else { return }
        layerView.isHidden = false
        backdrop?.isHidden = false
        canvas?.isHidden = false
        if next.dark != page?.dark {
            backdrop?.appearance = NSAppearance(named: next.dark ? .darkAqua : .aqua)
        }
        if next.covered != (page?.covered ?? false) {
            // A sheet, picker or plugin menu draws above the entire window.
            // Leave WebKit in place so editors never lose first responder.
            parent.addSubview(layerView, positioned: next.covered ? .below : .above, relativeTo: web)
        }
        page = next
        updatePanelTint()
    }

    // The tray host may insert its own nearly opaque tint after the
    // WebView loads. Keep its animated theme colour as a light wash on top
    // of the actual behind-window material, including on first panel show.
    fileprivate func updatePanelTint() {
        guard page?.panel == true, backdrop != nil,
              let tint = web?.superview?.subviews.first(where: { $0.identifier?.rawValue == "magpie-tint" })
        else { return }
        let value: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : 0.22
        if tint.alphaValue != value { tint.alphaValue = value }
    }

    func activate(_ item: Choice) {
        guard let web, local(web.url), page?.covered == false, !item.disabled else { return }
        press(item.id)
    }

    func press(_ id: String) {
        guard let web, local(web.url), page?.covered == false else { return }
        web.window?.makeFirstResponder(web)
        web.callAsyncJavaScript("window.macLayout?.activate(key)", arguments: ["key": id],
                                in: nil, in: Self.world, completionHandler: nil)
    }
}

// The content, divider and title-bar tools keep their original pointer,
// drag, focus and keyboard handling. Only native controls take a hit.
private final class ChromeView: NSHostingView<MacWindow> {
    override func scrollWheel(with event: NSEvent) {
        if let web = superview?.subviews.compactMap({ $0 as? WKWebView }).first {
            web.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let page = rootView.session.page else { return nil }
        let p = convert(point, from: superview)
        guard !page.covered, bounds.contains(p) else { return nil }
        let y = isFlipped ? p.y : bounds.height - p.y
        let target = CGPoint(x: p.x / page.scale, y: y / page.scale)
        let layout = rootView.session.surfaces
        let inline = layout?.width == page.width && layout?.fields.contains(where: { $0.frame.contains(target) }) == true
        guard inline || page.hit(x: p.x, y: y, width: bounds.width) else { return nil }
        return super.hitTest(point)
    }
}

import AppKit
import WebKit

// Exercise the shipped desktop assets without opening a gateway, loading a
// user's on-disk configuration, or allowing writes to a real agent.
final class Fixture: NSObject, WKURLSchemeHandler {
    private let assets = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .appendingPathComponent("internal/gui/assets")
    private let gateway: [String: Any] = ["url":"http://127.0.0.1:3425", "running":true, "window":true, "calls":[], "models":[], "keys":[]]
    var language = "zh"
    var noBird = false
    var slow = false
    private var waiting = Set<ObjectIdentifier>()
    private var settings: [String: Any] {
        ["lang":language, "theme":"light", "guideHidden":true, "textSize":100, "noBird":noBird]
    }
    private let catalog: [[String:Any]] = [[
        "package":"opencode-copilot-auth", "name":"GitHub Copilot", "icon":"githubcopilot",
        "providers":["github-copilot"], "summary":["en":"Your GitHub Copilot plan."],
        "npm":["version":"0.0.9","weekly":48213,"publisher":"test"]
    ]]
    private let plugins: [String:Any] = ["bun":true, "bunVersion":"1.3.0", "plugins":[]]
    private var agents: [[String: Any]] {
        [("claude", "Claude Code", "claudecode-color", "Claude Opus 4.6"),
         ("codex", "Codex", "codex-color", "GPT-5.4"),
         ("opencode", "OpenCode", "opencode", "DeepSeek V4 Pro"),
         ("gemini", "Gemini CLI", "geminicli-color", "Gemini 3 Pro")].map { id, name, icon, model in
            let value = id + "/" + model
            let option = ["value":value, "label":model, "ref":value, "icon":icon]
            let field: [String: Any] = ["key":"model", "label":"model", "value":value, "options":[option]]
            return ["id":id, "name":name, "icon":icon, "path":"/test/" + id, "wired":true, "fields":[field]]
        }
    }
    private var providers: [[String: Any]] {
        [("anthropic","Anthropic","anthropic"), ("openai","OpenAI","openai"),
         ("google","Google AI","gemini-color"), ("deepseek","DeepSeek","deepseek-color")].map { id, name, icon in
            ["id":id, "name":name, "icon":icon, "preset":id, "host":"api." + id + ".com",
             "models":[["id":"example", "on":true]], "agents":[], "key":["set":true,"masked":"••••"]]
        }
    }
    private func api(_ url: URL) -> Any {
        switch url.path {
        case "/api/usage", "/api/usage/requests": return UsageFixture().report(url)
        case "/api/usage/heatmap": return UsageFixture().heatmap()
        case "/api/context": return ["days":7, "agents":[], "sessions":[]] as [String:Any]
        case "/api/sessions/stats": return ["from":"", "to":"", "days":[], "agents":[String:String]()] as [String:Any]
        case "/api/sessions/progress": return ["indexing":false]
        case "/api/sessions": return ["sessions":[], "dirs":[]]
        case "/api/library":
            return ["dir":"/test/library", "backups":"/test/backups", "home":"/test",
                    "instructions":["agents":[], "sets":[]], "agents":[], "servers":[], "foundServers":[],
                    "projects":[], "foundSkills":[], "skills":[], "problems":[], "hooks":[]] as [String:Any]
        case "/api/agents-off": return []
        case "/api/state": return ["agents": agents, "profiles": [], "settings": settings, "gateway":gateway["url"]!]
        case "/api/providers": return ["providers":providers, "presets":[], "excluded":[], "gateway":gateway]
        case "/api/plugins": return plugins
        case "/api/plugins/market", "/api/plugins/listings": return ["listings":catalog, "state":plugins]
        case "/api/plugins/search": return ["hits":catalog]
        case "/api/plugins/page": return ["readme":"# GitHub Copilot\n\nREADME loaded."]
        case "/api/groups": return ["groups":[]]
        case "/api/usage/quotas", "/api/fonts": return []
        case "/api/settings": return settings
        case "/api/update": return ["current":"0.2.0", "state":"error", "error":"GitHub's release page named no release (302 Found)"]
        default: return [String: Any]()
        }
    }
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        let url = task.request.url!
        let path = url.path
        let mime = ["html":"text/html", "js":"text/javascript", "css":"text/css", "svg":"image/svg+xml",
                    "png":"image/png", "":"application/json"]
        let data: Data
        if path == "/boot.js" {
            data = Data("window.bootPrefs={lang:'\(language)',theme:'light',pin:true,reduceMotion:false,noBird:\(noBird)};".utf8)
        } else if path == "/wails/runtime.js" {
            data = Data("export const Window={};".utf8)
        } else if path.hasPrefix("/api/") {
            data = try! JSONSerialization.data(withJSONObject: api(url))
        } else {
            let base = ["/app.js", "/updatesource.js"].contains(path)
                ? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("dist/mac-ui/update")
                : assets
            let file = base.appendingPathComponent(path == "/" ? "index.html" : path).standardizedFileURL
            guard file.path.hasPrefix(base.path + "/"), let bytes = try? Data(contentsOf: file) else {
                task.didFailWithError(URLError(.fileDoesNotExist))
                return
            }
            data = bytes
        }
        let type = path == "/" ? "text/html" : mime[url.pathExtension] ?? "application/json"
        if slow && ["/api/plugins/market", "/api/plugins/listings", "/api/plugins/page"].contains(path) {
            let id = ObjectIdentifier(task)
            waiting.insert(id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
                guard let self, self.waiting.remove(id) != nil else { return }
                self.send(task, url, type, data)
            }
        } else {
            send(task, url, type, data)
        }
    }
    private func send(_ task: WKURLSchemeTask, _ url: URL, _ type: String, _ data: Data) {
        task.didReceive(HTTPURLResponse(url:url, statusCode:200, httpVersion:nil,
                                        headerFields:["Content-Type":type + "; charset=utf-8"])!)
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) { waiting.remove(ObjectIdentifier(task)) }
}

@main
@MainActor
final class Preview: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let test = Preview()
        app.delegate = test
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(test) { app.run() }
    }
    var window: NSWindow!
    var web: WKWebView!
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            do {
                try await check()
                print("PASS macOS navigation")
                exit(0)
            } catch {
                print("FAILED", error)
                exit(1)
            }
        }
    }

    struct Failure: Error { let expected: String }
    func present(panel: Bool, language: String = "zh", slow: Bool = false, noBird: Bool = false, view: String = "agents") {
        let rect = NSRect(x: 0, y: 0, width: panel ? 440 : 1120, height: panel ? 480 : 760)
        let mask: NSWindow.StyleMask = panel ? [.borderless] : [.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView]
        window = NSWindow(contentRect: rect, styleMask: mask, backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let fixture = Fixture()
        fixture.language = language
        fixture.noBird = noBird
        fixture.slow = slow
        config.setURLSchemeHandler(fixture, forURLScheme: "wails")
        web = WKWebView(frame: rect, configuration: config)
        web.autoresizingMask = [.width,.height]
        window.contentView!.addSubview(web)
        window.center()
        window.orderFrontRegardless()
        web.load(URLRequest(url: URL(string: "wails://localhost/?" + (panel ? "mode=panel" : "view=" + view))!))
    }

    func waitFor(_ condition: String) async throws {
        for _ in 0..<80 {
            if (try? await web.evaluateJavaScript("!!(" + condition + ")") as? Bool) == true { return }
            try await Task.sleep(nanoseconds: 60_000_000)
        }
        throw Failure(expected:condition)
    }
    func screenshot(_ name: String) async throws {
        let captureEnabled = ProcessInfo.processInfo.environment["MAGPIE_UI_PREVIEW"] != nil
        try await Task.sleep(nanoseconds: captureEnabled ? 450_000_000 : 95_000_000)
        if let error = try await web.evaluateJavaScript("document.querySelector('#status.err')?.textContent || ''") as? String, !error.isEmpty {
            throw Failure(expected:name + " reported " + error)
        }
        guard captureEnabled else { return }
        let file = "dist/mac-ui/" + name + ".png"
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), file]
        try capture.run()
        capture.waitUntilExit()
        guard capture.terminationStatus == 0 else { throw Failure(expected:"window capture " + name) }
    }
    func choose(_ symbol: String) async throws {
        try await waitForSession("choice " + symbol) { s in
            guard let page = s.page, !page.covered else { return false }
            return page.items.contains { $0.symbol == symbol } || page.actions.contains { $0.symbol == symbol }
                || page.toggle?.symbol == symbol
        }
        guard let session = Presentation.attached(to: web), let page = session.page,
              let action = (page.items + page.actions + [page.toggle].compactMap { $0 }).first(where: { $0.symbol == symbol }) else {
            throw Failure(expected:"choice " + symbol)
        }
        session.activate(action)
    }
    // Dispatch only to the isolated test window, never to the system pointer.
    func click(x: CGFloat, y: CGFloat) {
        let position = NSPoint(x:x, y:window.contentView!.bounds.height-y)
        let stamp = ProcessInfo.processInfo.systemUptime
        func mouse(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with:type, location:position, modifierFlags:[], timestamp:stamp,
                windowNumber:window.windowNumber, context:nil, eventNumber:1, clickCount:1, pressure:1)!
        }
        NSApp.postEvent(mouse(.leftMouseUp), atStart:true)
        window.sendEvent(mouse(.leftMouseDown))
    }

    func checkBirds(off: Bool) async throws {
        present(panel:false, language:"en", slow:true, noBird:off, view:"plugins")
        try await waitFor("document.documentElement.classList.contains('mac-ui') && document.querySelector('#view-plugins .pm-find input')")
        if !off, Presentation.attached(to:web)?.page?.still == false {
            try await waitFor("document.querySelector('.sk-bird.roam svg .wing')")
            try await screenshot("loading")
        }
        try await web.evaluateJavaScript("""
            (() => {
                const input = document.querySelector('#view-plugins .pm-find input');
                input.value = 'copilot';
                input.dispatchEvent(new Event('input', {bubbles:true}));
            })()
            """)
        try await waitFor("document.querySelector('.pm-card[data-pkg=opencode-copilot-auth] .pm-sum')")
        try await web.evaluateJavaScript("document.querySelector('.pm-card[data-pkg=opencode-copilot-auth] .pm-sum').click()")
        try await waitFor("document.querySelector('#modal .pm-bounce')")
        try await Task.sleep(nanoseconds:300_000_000)
        guard Presentation.attached(to:web)?.page?.covered == true else { throw Failure(expected:"modal above SwiftUI") }
        if off {
            try await waitFor("document.documentElement.dataset.bird === 'off' && !document.querySelector('.sk-bird')")
        } else {
            try await waitFor("document.querySelector('#modal .pm-bounce .sk-bird svg .tail')")
            try await screenshot("plugin-bird")
        }
        try await waitFor("document.querySelector('#modal .pm-md p') && !document.querySelector('#modal .pm-bounce')")
        window.close()
        print("PASS plugin loading animation, setting enabled =", !off)
    }

    func check() async throws {
        defer { Finish.store.removePersistentDomain(forName:Finish.suite) }
        try checkMark()
        present(panel:false)
        try await waitFor("document.documentElement.classList.contains('mac-ui') && document.querySelector('.agent')")
        try await Task.sleep(nanoseconds: 800_000_000)
        try await waitForSession("native switches") { $0.surfaces?.fields.contains { $0.kind == "switch" } == true }
        try await screenshot("agents")
        let control = Presentation.attached(to:web)!.surfaces!.fields.first { $0.kind == "switch" }!
        click(x:control.frame.midX, y:control.frame.midY)
        try await waitForSession("confirmation in front") { $0.page?.covered == true }
        try await screenshot("confirmation")
        try await web.evaluateJavaScript("document.dispatchEvent(new KeyboardEvent('keydown', {key:'Escape', bubbles:true}))")
        try await waitForSession("confirmation dismissed") { $0.page?.covered == false }
        try await Task.sleep(nanoseconds:250_000_000)
        click(x:64, y:305)
        try await waitFor("document.querySelector('#view-providers:not([hidden]) .provider')")
        try await screenshot("providers")
        try await choose("usage")
        try await waitFor("document.querySelector('#usagePane:not([hidden]) #stats .kpi b')")
        try await waitFor("document.querySelector('#stats .kpi b[data-mac-usage]') && document.querySelector('#chart .bars[data-mac-usage]')")
        try await waitForSession("24 native bars") { $0.surfaces?.usage?.plot?.bars.count == 24 }
        try await screenshot("usage")
        try await web.evaluateJavaScript("document.querySelector('#stats .kpi-pick').click()")
        try await waitForSession("cache picker") { $0.page?.covered == true }
        try await screenshot("cache-picker")
        try await web.evaluateJavaScript("document.dispatchEvent(new KeyboardEvent('keydown', {key:'Escape', bubbles:true}))")
        try await waitForSession("cache picker dismissed") { $0.page?.covered == false }
        try await web.evaluateJavaScript("document.documentElement.dataset.theme='dark';void 0")
        try await screenshot("usage-dark")
        try await web.evaluateJavaScript("document.querySelectorAll('#period .opt')[2].click()")
        try await waitForSession("7 daily buckets") { $0.surfaces?.usage?.plot?.bars.count == 7 }
        try await web.evaluateJavaScript("document.querySelectorAll('#period .opt')[0].click()")
        try await waitForSession("back to today") { $0.surfaces?.usage?.plot?.bars.count == 24 }
        try await web.evaluateJavaScript("document.documentElement.dataset.theme='light';void 0")
        try await choose("usage-requests")
        try await waitFor("document.querySelector('#ledgerPane:not([hidden]) .led-strip .v')")
        try await waitFor("document.querySelector('#ledHeat .heat-grid')")
        try await screenshot("requests")
        try await choose("usage-sessions")
        try await waitFor("!document.querySelector('#sessionsPane').hidden")
        try await waitForSession("native sessions tab") { $0.page?.items.contains { $0.symbol == "usage-sessions" && $0.selected } == true }
        try await screenshot("usage-sessions")
        try await choose("usage-context")
        try await waitFor("document.querySelector('#contextPane:not([hidden]) .ctx-none')")
        try await screenshot("usage-context")
        print("PASS usage range, cache menu and all four tabs")
        try await choose("prefs")
        try await waitFor("document.querySelector('#view-settings:not([hidden]) .pref') && document.querySelector('.nav-s')")
        try await screenshot("settings")
        try await checkSettingsScroll()
        Finish.store.set("frosted", forKey:Finish.key)
        try await screenshot("frosted")
        Finish.store.removeObject(forKey:Finish.key)
        try await web.evaluateJavaScript("window.holdStill(true)")
        try await waitFor("document.documentElement.dataset.motion === 'reduce'")
        try await Task.sleep(nanoseconds:100_000_000)
        guard Presentation.attached(to:web)?.page?.still == true else { throw Failure(expected:"reduce motion") }
        try await web.evaluateJavaScript("window.holdStill(false)")
        try await choose("setTab-privacy")
        try await waitFor("!document.querySelector('#setPage-privacy').hidden")
        try await choose("setTab-about")
        try await waitFor("document.querySelector('#setPage-about:not([hidden]) #updateSourcePick')?.title === 'https://github.com/doudou0611/magpie-for-mac/releases'")
        try await waitFor("document.querySelector('.update-mirror-row .val')?.textContent.includes('github.com')")
        try await waitFor("document.querySelector('#setPage-about').textContent.includes('未找到发布版本')")
        try await screenshot("about")
        print("PASS fork release link and download source")
        try await choose("agents")
        try await waitFor("!document.querySelector('#view-agents').hidden")
        try await choose("sideToggle")
        try await waitFor("!document.body.classList.contains('side-nav')")
        window.setContentSize(NSSize(width:660, height:600))
        try await web.evaluateJavaScript("document.documentElement.dataset.theme='dark';void 0")
        try await screenshot("compact")
        window.close()
        present(panel:true)
        try await waitFor("document.documentElement.classList.contains('mac-ui') && document.querySelector('.agent')")
        try await screenshot("panel")
        try await choose("stats")
        try await waitFor("document.body.dataset.ptab === 'stats'")
        try await waitFor("document.querySelector('#panelUsage .pu-tot')")
        try await screenshot("panel-usage")
        try await waitForSession("panel totals") { $0.surfaces?.usage?.metrics.count == 4 }
        window.close()
        try await checkBirds(off:false)
        try await checkBirds(off:true)
        try await routes()
        try await languages()
    }
}

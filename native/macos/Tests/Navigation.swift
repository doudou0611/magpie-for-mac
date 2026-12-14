import AppKit
import WebKit

extension Preview {
    func checkSettingsScroll() async throws {
        try await waitForSession("settings rendered in one scrolling layer") {
            $0.page?.page == "settings" && $0.surfaces?.panes.isEmpty == true &&
                $0.surfaces?.fields.isEmpty == true
        }
        let distance = try await web.evaluateJavaScript("""
            (() => {
                const v = document.querySelector('#view-settings');
                const card = v.querySelector('#setPage-general .list');
                if (!card || v.querySelector('[data-mac-control]')) return -1;
                const top = card.getBoundingClientRect().top;
                v.scrollTop += 240;
                return top - card.getBoundingClientRect().top;
            })()
            """) as? Double
        guard let distance, distance > 40 else { throw Failure(expected:"settings moved with rows") }
        for step in [60, 350, 130, 260, 0] {
            _ = try await web.evaluateJavaScript("document.querySelector('#view-settings').scrollTop = \(step)")
            try await Task.sleep(nanoseconds: 35_000_000)
            guard let surfaces = Presentation.attached(to:web)?.surfaces,
                  surfaces.panes.isEmpty, surfaces.fields.isEmpty else {
                throw Failure(expected:"no detached settings edges during scroll")
            }
        }
        try await Task.sleep(nanoseconds: 180_000_000)
        try await waitForSession("no replacement plates after scrolling") {
            $0.surfaces?.panes.isEmpty == true && $0.surfaces?.fields.isEmpty == true
        }
        print("PASS settings scroll and settle")
    }

    func waitForSession(_ expected: String, _ accepts: (Presentation) -> Bool) async throws {
        for _ in 0..<80 {
            if let session = Presentation.attached(to:web), accepts(session) { return }
            try await Task.sleep(nanoseconds:60_000_000)
        }
        if let session = Presentation.attached(to:web) {
            print("Window state", session.page?.page ?? "?", "covered", session.page?.covered ?? false,
                "panes", session.surfaces?.panes.count ?? -1, "controls", session.surfaces?.fields.count ?? -1)
        }
        print(try await web.evaluateJavaScript("""
            JSON.stringify([...document.querySelectorAll('.ag-conn,main.view:not([hidden]),.dragging,#status.err')].slice(0,6).map(el => {
                const r = el.getBoundingClientRect();
                return [el.className, +el.hasAttribute('data-mac-control'), r.x, r.y, r.width, r.height,
                    document.elementFromPoint(r.left+r.width/2,r.top+r.height/2)?.className];
            }))
            """) ?? "")
        try? await screenshot("failure")
        throw Failure(expected:expected)
    }

    func routes() async throws {
        present(panel:false)
        try await waitFor("document.documentElement.classList.contains('mac-ui') && document.querySelector('.agent')")
        try await waitForSession("main routes") { ($0.page?.items.filter { $0.kind == "route" }.count ?? 0) >= 12 }
        for id in ["sessions","library","artifacts","routing","groups","gateway","masking","plugins","agents"] {
            try await choose(id)
            try await waitFor("document.querySelector('#view-\(id):not([hidden])')")
            try await waitForSession("route " + id) { $0.page?.page == id }
            try await screenshot("page-" + id)
        }
        try await choose("models")
        try await waitForSession("folded group") { $0.page?.items.contains { $0.symbol == "providers" } == false }
        try await choose("models")
        try await waitForSession("expanded group") { $0.page?.items.contains { $0.symbol == "providers" } == true }
        window.close()
        print("PASS built-in pages and navigation groups")
    }

    func languages() async throws {
        for (code, lang) in [("en","en"), ("ja","ja-JP"), ("zh-TW","zh-TW"), ("de","de-DE")] {
            present(panel:false,language:code,view:"usage")
            try await waitFor("document.querySelector('#chart .bars[data-mac-usage]')")
            try await waitForSession("usage in " + lang) {
                $0.page?.lang == lang && $0.surfaces?.usage?.metrics.count == 4
            }
            if code == "en" { try await screenshot("usage-en") }
            if code == "de" {
                try await choose("sideToggle")
                try await waitFor("!document.body.classList.contains('side-nav')")
                window.setContentSize(NSSize(width:660, height:600))
                try await waitForSession("compact") { $0.page?.width == 660 }
                try await screenshot("usage-compact")
            }
            window.close()
            print("PASS usage", lang)
        }
    }
}

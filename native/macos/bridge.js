// Runs only in the desktop WKWebView's isolated world. The page still
// decides which actions exist, their labels, order and state. Never copy
// form values, account objects, plugin HTML or responses to Swift.
if (window.macLayout || location.protocol !== "wails:" || location.host !== "localhost" ||
    location.pathname !== "/" || !document.body.matches("body.mac:is(.window,.panel)") ||
    !document.querySelector("header.top #pageTitle")) return;

const one = selector => document.querySelector(selector);
const all = (selector, node = document) => Array.from(node.querySelectorAll(selector));
const visible = el => !!el?.getClientRects().length && !el.closest("[hidden]");
const words = el => el?.textContent.trim() || "";
const body = document.body, root = document.documentElement;
const panel = body.classList.contains("panel");
let covered = false;
let targets = new Map(), fields = new Map(), refreshFields, last = "", queued = false;
const scheme = matchMedia("(prefers-color-scheme: dark)");
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const mounted = document.createElement("style");
const numbers = new WeakMap();
let serial = 0;
function keyOf(node) {
    if (!numbers.has(node)) numbers.set(node, String(++serial));
    return numbers.get(node);
}
function read() {
    queued = false;
    if (root.classList.contains("magpie-asleep")) return;
    const side = body.classList.contains("side-nav");
    const next = new Map();
    function choice(el, kind, name, symbol) {
        // Magpie rebuilds the active tab list on a selection. Keep a
        // stable identity for named tabs across that DOM replacement.
        if (kind === "tab" && symbol) numbers.set(el, "tab:" + symbol);
        const id = keyOf(el);
        next.set(id, el);
        const tip = el.title || el.getAttribute("aria-label") || el.dataset.tt || "";
        return {
            id, kind, symbol: symbol || el.id, label: name || tip || words(el),
            help: tip, count: words(el.querySelector("em")),
            selected: el.matches(".on,.cur,[aria-current=page],[aria-selected=true],[aria-pressed=true]"),
            badge: el.matches(".has-dot,.has-new") || !!el.querySelector(".up,.nav-new"),
            expanded: el.hasAttribute("aria-expanded") ? el.getAttribute("aria-expanded") === "true" : null,
            disabled: el.matches(":disabled,.busy,[aria-disabled=true]"),
            busy: el.matches(".spin,.busy"), off: el.classList.contains("off")
        };
    }
    const items = [];
    function nav(scope) {
        if (!scope) return;
        for (const el of scope.children) {
            if (!visible(el)) continue;
            if (el.matches(".nav-gl")) {
                const fold = el.querySelector(".nav-gl-fold");
                items.push(choice(fold || el, "heading", words(el), el.dataset.gl));
            } else if (el.matches("button[data-view]")) {
                items.push(choice(el, "route", words(el.querySelector("span[data-t]")) || words(el), el.dataset.view));
            } else if (el.matches(".nav-sub:not(.leaving)")) {
                const usage = el.dataset.view === "usage" ? all("#usageTab [data-seg]") : [];
                let subIndex = 0;
                for (const sub of all(".nav-s, .nav-sl", el).filter(visible)) {
                    items.push(choice(sub, sub.matches(".nav-sl") ? "section" : "tab",
                        words(sub.querySelector(":scope > span:not(.nav-s-ic)")) || words(sub),
                        sub.dataset.of || (usage.length && sub.matches(".nav-s") ?
                            "usage-" + usage[subIndex++]?.dataset.seg : "")));
                }
            } else if (el.matches("#prefs,#sideGw")) {
                items.push(choice(el, el.id === "prefs" ? "route" : "gateway", words(el.querySelector("span"))));
            }
        }
    }
    // A page the use-for picks left out waits under "More features" at the
    // sidebar's foot (usefor.js); the native sidebar draws no web button of
    // its own. The fold comes as a heading that opens it, a row as its Open
    // button, so those pages stay a click away here as they do in a browser.
    function more() {
        const box = one(".uf-more");
        if (!box || !visible(box)) return;
        const head = box.querySelector(".uf-more-h");
        if (head && visible(head))
            items.push(choice(head, "heading", words(head.querySelector("span")), "more"));
        const list = box.querySelector(".uf-more-list");
        if (!list || list.hidden) return;
        for (const row of all(".uf-more-row", list)) {
            if (!visible(row)) continue;
            const open = row.querySelector("button.text");
            const view = row.dataset.view || "";
            if (!open || !view) continue;
            const item = choice(open, "route", words(row.querySelector(".uf-more-n")) || view, view);
            item.selected = !!one(`#nav button[data-view="${view}"]`)
                ?.matches(".on,.cur,[aria-current=page],[aria-selected=true],[aria-pressed=true]");
            items.push(item);
        }
    }
    if (!panel) {
        nav(one("#nav"));
        if (side) nav(one(".side-foot"));
        more();
    } else {
        for (const b of all("#ptabs button[data-ptab]").filter(visible))
            items.push(choice(b, "route", words(b.querySelector("span")), b.dataset.ptab));
    }
    const actions = all("header.top .actions button").filter(b => visible(b) &&
        (b.id !== "updateHide" || visible(one("#update")))).map(b =>
            choice(b, "tool", b.id === "update" ? words(b) : ""));
    const control = id => visible(one(id)) ? choice(one(id), "tool") : null;
    const crumb = one("#crumb");
    const current = one("main.view:not([hidden])");
    const page = current?.id.slice(5) || "agents";
    const chrome = one("header.top");
    const width = innerWidth;
    const styles = getComputedStyle(root);
    const zoom = parseFloat(styles.getPropertyValue("--zoom")) || 1;
    const header = chrome.getBoundingClientRect();
    const right = chrome.querySelector(".actions").getBoundingClientRect().left;
    let limit = right;
    if (side && current) {
        for (const tool of all(".lib-head, .set-head, .pm-head, .afloat", current)) {
            if (!visible(tool) || getComputedStyle(tool).position !== "fixed") continue;
            for (const el of all("button,input,label", tool).filter(visible))
                limit = Math.min(limit, el.getBoundingClientRect().left);
        }
    }
    covered = all("body > .pop, #modal, dialog[open], .proto-menu, .profiles.open, .msheet, body > [role=dialog]")
        .some(visible);
    refreshFields?.();
    const state = {
        panel, page, covered, width, zoom, items, actions,
        sidebar: side ? one("#side").getBoundingClientRect().width : 0,
        header: header.height, limit, tools: width - right,
        tabs: panel ? (visible(one("#ptabs")) ? one("#ptabs").getBoundingClientRect().bottom - header.bottom : 0)
                    : (side ? 0 : parseFloat(getComputedStyle(chrome).marginBottom)),
        title: (side && words(crumb?.querySelector("b"))) || words(one("#pageTitle")),
        lang: root.lang, general: page === "settings" && visible(one("#setPage-general")) && !current.classList.contains("set-searching"),
        back: control("#navBack"), parent: control(".crumb-up"), toggle: control("#sideToggle"),
        dark: root.dataset.theme ? root.dataset.theme === "dark" : scheme.matches,
        monochrome: !!root.dataset.colorblind,
        still: root.dataset.motion === "reduce" || reduced.matches,
        accent: styles.getPropertyValue("--accent").trim(),
        font: styles.getPropertyValue("--ui-font").trim().split(",")[0].replace(/["']/g, ""),
        focus: numbers.get(document.activeElement) || ""
    };
    targets = next;
    const json = JSON.stringify(state);
    if (json === last) return;
    window.webkit.messageHandlers.presentation.postMessage(json);
    last = json;
}
function refresh() {
    if (queued) return;
    queued = true;
    requestAnimationFrame(read);
}
function blocked() {
    return !!one("#modal:not([hidden]),dialog[open]");
}
window.macLayout = {
    mount(clear) {
        if (!mounted.isConnected) {
            mounted.textContent = sheet;
            document.head.append(mounted);
            root.classList.add("mac-ui");
            if (clear) { root.classList.add("mac-clear"); watchCards(); }
            // Re-measure Wails' own resize/placement and panel fitting rules.
            dispatchEvent(new Event("resize"));
            refresh();
        }
    },
    activate(key) {
        if (key.startsWith("tab:") && !targets.get(key)?.isConnected) read();
        const el = targets.get(key) || fields.get(key);
        if (fields.has(key)) {
            const rect = el.getBoundingClientRect();
            const hit = document.elementFromPoint(rect.left + rect.width/2, rect.top + rect.height/2);
            if (!hit || !el.contains(hit)) return;
        }
        if (!blocked() && el?.isConnected && visible(el) && !el.disabled) el.click();
    }
};
// Watch navigation, never a session's streamed text or an artifact's subtree.
const changes = new MutationObserver(refresh);
const watch = { attributes: true, attributeFilter: ["class","hidden","lang","style","data-open-at","disabled","title","aria-pressed",
    "aria-expanded","aria-selected","aria-current","data-theme","data-colorblind","data-motion","data-nav-shut","data-ptab"] };
for (const node of [root, body]) changes.observe(node, { ...watch, childList: true });
for (const node of all("header.top, #side, #ptabs, #modal, #pop, .profiles, main.view"))
    changes.observe(node, { ...watch, attributeFilter: watch.attributeFilter.filter(a => a !== "style"),
        ...(node.matches("main.view,#modal,#pop,.profiles") ? {} : { subtree: true, childList: true, characterData: true }) });
changes.observe(document.head, { subtree: true, childList: true });
const size = new ResizeObserver(refresh);
for (const node of all("header.top, #side, #ptabs, header.top .actions, .view")) size.observe(node);
for (const event of ["resize","focusin","focusout","pageshow"])
    addEventListener(event, refresh, true);
for (const query of [scheme, reduced]) query.addEventListener("change", refresh);
read();

// Track visible groups, never individual cells in a long table. Large
// scroll ranges get bounded surfaces that end just outside the viewport.
function watchCards() {
    const selector = [
        ".list, .subscription-card, .qt-wrap, .quota-all, .pq-card, .pu-card, .pu-tot, .pu-heat",
        "#stats > .kpi, #stats.empty, #chart, #ledKpi > .blk, .led-vias, .led-trend, .led-heat",
        ".led-up, .led-speed, .led-wrap, .sess-card, #sessChart, #sessStats > .kpi",
        ".ctx-card, .ctx-agent, .ctx-tune, .ctx-none, .pm-hero, .pm-rank, .lib-empty, .lib-mcpsum, .rt-gal-card, #rt, .msk-card, .msk-demo"
    ].join(", ");
    let previous = "", active, frame = 0;
    const pending = () => { frame ||= requestAnimationFrame(update); };
    refreshFields = pending;
    const cards = new Set();
    const widgets = [
        "#usageTab, #quotaView, #quotaMode, #sessRange, #ledStatus, #ledMetric, #ledSplit, #ledHeatMetric",
        "#ctxRange .segs, .row.agent > button.ag-conn, .row.provider > button.pswitch, #agentsManage .ag-manage-button",
        "#view-groups .segs[data-kind]",
        "#view-gateway .segs[data-kind], #view-library .segs[data-kind], #view-plugins .feat-row .lib-switch"
    ].join(", ");
    let mountedFields = new Set(), moving = 0;
    function controls(view, bounds) {
        const result = [], next = new Set(), buttons = new Map();
        if (!moving && !covered && !one(".dragging") && !panel && !view.matches("#view-settings,#view-sessions,#view-artifacts")) {
            for (const el of all(widgets, view)) {
                if (result.length >= 30) break;
                if (!visible(el) || el.matches(":disabled,:focus-within,[aria-disabled=true]") || el.closest("[inert],.editor,.sheet,.dialog,.plugin-slot")) continue;
                const r = el.getBoundingClientRect();
                if (r.top < bounds.top || r.bottom > bounds.bottom || r.left < bounds.left || r.right > bounds.right || r.width < 24 || r.height < 16 || r.height > 40) continue;
                const hit = document.elementFromPoint(r.left + r.width/2, r.top + r.height/2);
                if (!hit || !el.contains(hit)) continue;
                const kind = el.matches(".segs") ? "segments" : el.matches(".ag-manage-button") ? "manage" : "switch";
                const item = {id:keyOf(el), kind, x:r.left, y:r.top, w:r.width, h:r.height,
                    selected:el.matches(".on"), help:el.title || "", label:el.getAttribute("aria-label") || words(el), options:[]};
                if (kind === "segments") {
                    const opts = all(":scope > button.opt", el);
                    if (!opts.length || opts.some(o => !visible(o) || o.disabled || o.children.length || o.title || o.dataset.say || !words(o))) continue;
                    item.options = opts.map(o => ({id:keyOf(o), label:words(o), width:o.getBoundingClientRect().width, selected:o.matches(".on")}));
                    if (item.options.reduce((n,o) => n + o.width, 0) > r.width + 1) continue;
                    for (const opt of opts) buttons.set(keyOf(opt), opt);
                } else {
                    if (kind === "manage") item.label = words(el);
                    buttons.set(item.id, el);
                }
                result.push(item);
                next.add(el);
            }
        }
        for (const el of mountedFields) if (!next.has(el)) el.removeAttribute("data-mac-control");
        for (const el of next) if (!mountedFields.has(el)) el.setAttribute("data-mac-control","");
        mountedFields = next;
        fields = buttons;
        return result;
    }
    // Use the overview's existing formatted values and the ledger's own
    // totals. The page remains the source of tooltips, pickers and actions.
    let drawn = new Set();
    function usageDisplay(view, bounds) {
        const next = new Set(), metrics = [];
        let plot = null;
        function visibleInView(r) {
            return r.width > 0 && r.height > 0 && r.top >= bounds.top && r.bottom <= bounds.bottom;
        }
        if (!moving && !covered &&
            (view.id === "view-usage" || panel && body.dataset.ptab === "stats")) {
            const compact = panel;
            const overview = !panel && visible(one("#usagePane"));
            const tiles = compact ? "#panelUsage .pu-tot > .blk" : overview ? "#stats > .kpi" : "#ledKpi > .blk";
            const order = overview ? ["token","cache","reasoning","calls"] : ["token","calls","cost","cache","speed"];
            all(tiles).forEach((tile, index) => {
                const name = tile.querySelector(overview ? ":scope > span, :scope > .kpi-pick" : ".k");
                const value = tile.querySelector(overview ? ":scope > b" : ".v");
                if (!order[index] || !visible(name) || !visible(value) || !words(value) || tile.matches(":focus-within") ||
                    value.children.length || name.matches(".open")) return;
                const label = name.getBoundingClientRect(), r = value.getBoundingClientRect();
                if (!visibleInView(label) || !visibleInView(r) || r.width < 64 || name.scrollWidth > name.clientWidth + 1) return;
                const pick = name.matches("button");
                metrics.push({id:keyOf(tile), kind:order[index], label:words(name), value:words(value),
                    x:r.left, y:label.top, w:r.width, h:r.bottom - label.top, pick, compact});
                next.add(name);
                next.add(value);
            });
            const area = overview && one("#chart .bars");
            if (area && visible(area)) {
                const r = area.getBoundingClientRect();
                if (visibleInView(r) && r.top - 26 >= bounds.top && area.children.length &&
                    area.children.length <= 366 && area.scrollWidth <= r.width + 1) {
                    const bars = all(".bar", area).map(b => ({
                        input: parseFloat(b.querySelector(".in")?.style.height) / 100,
                        output: parseFloat(b.querySelector(".out")?.style.height) / 100
                    }));
                    if (bars.length && bars.every(b => Number.isFinite(b.input + b.output))) {
                        plot = {x:r.left, y:r.top, w:r.width, h:r.height, bars};
                        next.add(area);
                    }
                }
            }
        }
        for (const el of drawn) if (!next.has(el)) el.removeAttribute("data-mac-usage");
        for (const el of next) if (!drawn.has(el)) el.setAttribute("data-mac-usage","");
        drawn = next;
        return metrics.length || plot ? {metrics, plot} : null;
    }
    const sizes = new ResizeObserver(pending);
    let groups;
    const invalidate = () => { groups = null; pending(); };
    const mutations = new MutationObserver(changes => {
        if (changes.some(c => c.target.matches?.(widgets + ", .segs > .opt") || c.target === active || c.target.matches?.(".set-page,.panel-usage,.panel-quota,.panel-routing,.usage-pane,.led-dash,#ledKpi .v,#stats .kpi,#chart,.pu-tot") ||
            [...c.addedNodes, ...c.removedNodes].some(n => n.matches?.(selector + ", .segs") || n.querySelector?.(selector + ", .segs")))) invalidate();
    });
    function update() {
        frame = 0;
        if (root.classList.contains("magpie-asleep")) return;
        const view = one("main.view:not([hidden])");
        if (!view) return;
        if (active !== view) {
            mutations.disconnect();
            // Settings scrolls asynchronously in WebKit. Keep the edges and
            // controls in that same layer, including during momentum scroll.
            // A second, even unanimated SwiftUI plate trails by a frame.
            if (!view.matches("#view-settings,#view-sessions,#view-artifacts")) {
                mutations.observe(view, {childList:true, subtree:true, attributes:true,
                    attributeFilter:["hidden","aria-checked","aria-pressed","disabled"]});
            }
            groups = null;
            active = view;
        }
        const bounds = view.getBoundingClientRect();
        const panes = [];
        const next = new Set();
        groups ??= view.id === "view-settings" ? [] :
            all(selector, view).filter(el => !el.parentElement.closest(selector));
        for (const el of groups) {
            if (panes.length >= 24) break;
            if (!visible(el)) continue;
            const r = el.getBoundingClientRect();
            const y = Math.max(bounds.top - 34, r.top);
            const h = Math.min(bounds.bottom + 34, r.bottom) - y;
            if (r.bottom <= bounds.top || r.top >= bounds.bottom || h < 12 || r.width < 36) continue;
            next.add(el);
            if (!cards.has(el)) sizes.observe(el);
            panes.push({id:keyOf(el), x:r.left, y, w:r.width, h, metric:el.matches("#stats .kpi,#ledKpi .blk")});
        }
        for (const el of cards) if (!next.has(el)) sizes.unobserve(el);
        cards.clear();
        for (const el of next) cards.add(el);
        const json = JSON.stringify({top:bounds.top, bottom:bounds.bottom, width:innerWidth, panes, fields:controls(view,bounds), usage:usageDisplay(view,bounds)});
        if (previous !== json) window.webkit.messageHandlers.presentation.postMessage(json);
        previous = json;
    }
    const pages = new MutationObserver(invalidate);
    for (const view of all("main.view")) {
        pages.observe(view, {attributes:true, attributeFilter:["hidden","class"]});
        sizes.observe(view);
    }
    pages.observe(body, {attributes:true, attributeFilter:["class","data-ptab"], childList:true});
    pages.observe(root, {attributes:true, attributeFilter:["class"]});
    addEventListener("scroll", e => {
        if (active?.id === "view-settings") return;
        if (e.target !== active && (!mountedFields.size || !active?.contains(e.target))) return;
        clearTimeout(moving);
        moving = setTimeout(() => { moving = 0; pending(); }, 110);
        pending();
    }, true);
    addEventListener("transitionend", e => {
        if (e.target.matches?.(".segs,.list,.usage-pane,.subscription-card,main.view")) pending();
    }, true);
    addEventListener("animationend", e => { if (e.target === active) pending(); }, true);
    addEventListener("resize", pending);
    pending();
}

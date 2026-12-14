"""Bind just the macOS build to this fork. Bail out on upstream contract changes."""
import base64
import json
import re
from pathlib import Path

repo = "doudou0611/magpie-for-mac"
src = Path(__file__).resolve().parent
root = src.parents[2]
out = root / "dist/mac-ui/update"
out.mkdir(parents=True, exist_ok=True)
overlay = {}


def adapt(path, pairs):
    source = root / "internal" / path
    content = source.read_text()
    for old, new in pairs:
        if content.count(old) != 1:
            raise SystemExit(f"{path}: the update contract changed, review {old[:60]!r}")
        content = content.replace(old, new)
    target = out / source.name
    target.write_text(content)
    overlay[str(source)] = str(target)


# Do not set MAGPIE_UPDATE_FEED. An override opts out of mandatory release
# signatures and provenance checks in upstream's test server mode.
adapt("update/source.go", [('''switch s := settings.Shared().UpdateSource; s {
	case settings.UpdateSourceSite, settings.UpdateSourceGitHub:
		return s
	}
	return ""''', 'return settings.UpdateSourceGitHub')])
adapt("update/fallback.go", [
    ('const releaseRepo = "yetone/magpie-releases"', f'const releaseRepo = "{repo}"'),
    ('channelsRepo = "yetone/magpie"', 'channelsRepo = releaseRepo'),
])
adapt("update/attest.go", [
    ('const attestRepo = "yetone/magpie-releases"', 'const attestRepo = releaseRepo'),
    (r'/workflows/release\.yml@refs/(heads/main|tags/v[0-9A-Za-z.+-]+)$',
     r'/workflows/macos-release\.yml@refs/heads/main$'),
])
adapt("update/notes.go", [('https://github.com/yetone/magpie-releases/releases/tag/v',
                          f'https://github.com/{repo}/releases/tag/v')])
adapt("cli/update_cli.go", [('switch s.UpdateSource {', 'switch update.Source() {')])
public = (src / "ed25519.pub").read_text().strip()
if len(base64.b64decode(public, validate=True)) != 32:
    raise SystemExit("Expected a raw Ed25519 public key")
key, = re.findall(r'^var signingKey = "[A-Za-z0-9+/=]+"$', (root / "internal/update/signed.go").read_text(), re.M)
adapt("update/signed.go", [(key, f'var signingKey = "{public}"')])

# Retain the mirror and schedule controls. Never rewrite the imported
# preferences, even when the original app was configured for site-only.
picker = (root / "internal/gui/assets/updatesource.js").read_text()
start = picker.index("window.updateSourcePick = function")
end = picker.index("\n};", start) + 3
adapt("gui/assets/updatesource.js", [
    (picker[start:end], '''window.updateSourcePick = function () {
  const b = $("#updateSourcePick");
  b.dataset.value = "github";
  b.removeAttribute("aria-haspopup");
  b.removeAttribute("aria-expanded");
  b.title = "https://github.com/@REPO@/releases";
  b.replaceChildren(el("span", "", "@REPO@"), svg(OUT, 12, 1.6));
  b.onclick = () => api("open", { url: "https://github.com/@REPO@/releases" }).catch(statusErr);
};'''.replace("@REPO@", repo)),
    ('from = s.updateSource;', 'from = "github";'),
])
# /releases/latest redirects to /releases before the first publication.
# Explain the empty feed. Keep the original diagnostic on hover, and never
# report a failed check as "up to date" or mask a download/signature error.
marker = '      if (u.mirror) {'
adapt("gui/assets/app.js", [(marker, '''      if (!u.latest && u.error?.startsWith("GitHub's release page named no release")) {
        sub.textContent = ({
          zh: "未找到发布版本，请查看下方更新源。",
          "zh-TW": "找不到發行版本，請查看下方的更新來源。",
          ja: "リリースが見つかりません。下の更新元を確認してください。",
          de: "Keine Veröffentlichung gefunden. Bitte die Updatequelle unten prüfen."
        })[locale] || "No release found. Check the update source below.";
      }
''' + marker)])
(out / "overlay.json").write_text(json.dumps({"Replace": overlay}, indent=2))

# Test-only overlay. Upstream's mock API explicitly expects the upstream
# repository, so leave its production tests untouched and bind the copy.
adapt("update/attest_test.go", [('/repos/yetone/magpie-releases/attestations/sha256:',
                                  f'/repos/{repo}/attestations/sha256:')])
overlay[str(root / "internal/update/mac_release_test.go")] = str(src / "mac_release_test.go.txt")
(out / "tests.json").write_text(json.dumps({"Replace": overlay}, indent=2))

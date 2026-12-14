"""Create the release zip from the authenticated app without executing it."""
import os
import plistlib
import shutil
import zipfile
from pathlib import Path

root = "magpie.app/Contents/"
files = ["Info.plist", "MacOS/magpie", "_CodeSignature/CodeResources",
         "Resources/Assets.car", "Resources/THIRD_PARTY_NOTICES", "Resources/magpie.icns"]
out = Path("dist/mac-release")
out.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile("dist/candidate/candidate.zip") as source:
    names = sorted(f.filename for f in source.infolist()
                   if not f.is_dir() and not f.filename.startswith("__MACOSX/"))
    if names != sorted(root + f for f in files):
        raise SystemExit("Unexpected app contents")
    info = plistlib.loads(source.read(root + "Info.plist"))
    if (info["CFBundleShortVersionString"] != os.environ["MAGPIE_MAC_VERSION"]
            or info["CFBundleIdentifier"] != "com.yetone.magpie"
            or info["CFBundleExecutable"] != "magpie" or "LSEnvironment" in info):
        raise SystemExit("Wrong version or app identity")
    with zipfile.ZipFile(out / "magpie-darwin-arm64.zip", "w") as target:
        for name in names:
            # update.Replaced compares size and mtime. A fixed ZIP epoch
            # makes two equally sized releases look like the same executable.
            entry = zipfile.ZipInfo(name, date_time=source.getinfo(name).date_time)
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.external_attr = (0o100755 if name == root + "MacOS/magpie" else 0o100644) << 16
            with source.open(name) as src, target.open(entry, "w") as dest:
                shutil.copyfileobj(src, dest)

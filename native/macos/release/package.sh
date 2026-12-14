#!/bin/bash
# Sign the exact bytes that internal/update verifies. The key stays out of dist.
set -euo pipefail
cd "$(dirname "$0")/../../.."
app=dist/magpie.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$version" == "${MAGPIE_MAC_VERSION:?}" ]]
codesign --verify --strict --deep "$app"
case "$(lipo -archs "$app/Contents/MacOS/magpie")" in
    arm64) arch=arm64 ;;
    x86_64) arch=amd64 ;;
    *) echo 'Expected one macOS architecture' >&2; exit 1 ;;
esac
mkdir -p dist/mac-release
ditto -c -k --sequesterRsrc --keepParent "$app" "dist/mac-release/magpie-darwin-$arch.zip"
exec native/macos/release/sign.sh "$arch"

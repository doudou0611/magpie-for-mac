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
key=${MAGPIE_MAC_KEY:-"$HOME/Library/Application Support/Magpie UI Signing/release.pem"}
public=$(openssl pkey -in "$key" -pubout -outform DER | tail -c 32 | openssl base64 -A)
[[ "$public" == "$(cat native/macos/release/ed25519.pub)" ]] || { echo 'Wrong signing key' >&2; exit 1; }
mkdir -p dist/mac-release
cd dist/mac-release
file="magpie-darwin-$arch.zip"
ditto -c -k --sequesterRsrc --keepParent ../magpie.app "$file"
shasum -a 256 "$file" > SHA256SUMS
{ printf 'magpie release %s\n' "$version"; cat SHA256SUMS; } > message
openssl pkeyutl -sign -rawin -inkey "$key" -in message -out signature
openssl pkeyutl -verify -rawin -inkey "$key" -in message -sigfile signature
openssl base64 -A -in signature -out SHA256SUMS.sig
shasum -a 256 -c SHA256SUMS

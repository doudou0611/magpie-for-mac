#!/bin/bash
# A local Mac can supply the compiled app when the hosted Mac queue is full.
# Bind that input to the exact release commit before CI can package it.
set -euo pipefail
cd "$(dirname "$0")/../../.."
commit=$(git rev-parse HEAD)
version=${MAGPIE_MAC_VERSION:?}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
dir=dist/candidate
mkdir -p "$dir"
if [[ "$1" == prepare ]]; then
    git diff --quiet HEAD --
    test -z "$(git ls-files --others --exclude-standard native/macos)"
    native/macos/build.sh
    native/macos/release/package.sh
    native/macos/release/check.sh
    cp dist/mac-release/magpie-darwin-arm64.zip "$dir/candidate.zip"
elif [[ "$1" != verify ]]; then
    exit 2
fi
digest=$(shasum -a 256 "$dir/candidate.zip" | cut -d ' ' -f1)
printf 'magpie mac candidate\n%s\n%s\n%s\n' "$commit" "$version" "$digest" > "$dir/message"
if [[ "$1" == prepare ]]; then
    key=${MAGPIE_MAC_KEY:-"$HOME/Library/Application Support/Magpie UI Signing/release.pem"}
    openssl pkeyutl -sign -rawin -inkey "$key" -in "$dir/message" -out "$dir/candidate.sig"
fi
# RFC 8410 SubjectPublicKeyInfo prefix for a raw 32-byte Ed25519 public key.
{ printf '\x30\x2a\x30\x05\x06\x03\x2b\x65\x70\x03\x21\x00'; openssl base64 -d -in native/macos/release/ed25519.pub; } > "$dir/key.der"
openssl pkeyutl -verify -rawin -pubin -inkey "$dir/key.der" -keyform DER \
    -in "$dir/message" -sigfile "$dir/candidate.sig"
if [[ "$1" == verify ]]; then
    python3 native/macos/release/archive.py
fi

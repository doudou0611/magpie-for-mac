#!/bin/sh
# Link the macOS presentation layer into the unmodified desktop executable.
set -eu
cd "$(dirname "$0")/../.."
src=native/macos
out=dist/mac-ui
mkdir -p "$out"
python3 "$src/release/configure.py"
arch=$(uname -m)
target="$arch-apple-macosx12.0"
sdk=$(xcrun --sdk macosx --show-sdk-path)
# Keep the frontend in the executable like the Wails assets. No lookups by
# working directory, and no writable script files loaded into a signed app.
{
    # Derive the SwiftUI logo from the actual header, including its masks.
    perl -0777 -ne '
        my ($bird) = /(<path id="bird" [^>]+>)/ or die "missing bird";
        $bird =~ s/currentColor/black/;
        print "let birdLayers = [\n";
        for my $name (qw(whole body tail wing)) {
            my $svg = qq{<svg xmlns="http://www.w3.org/2000/svg" width="132" height="132" viewBox="0 0 44 44">};
            if ($name eq "whole") { $svg .= $bird; }
            else {
                my ($cut) = m{(<clipPath id="bird-$name">.*?</clipPath>)}s or die "missing bird-$name";
                $svg .= qq{<defs>$cut</defs><g clip-path="url(#bird-$name)">$bird</g>};
            }
            print qq{    ##"$svg</svg>"##,\n};
        }
        print "]\n";
    ' internal/gui/assets/index.html
    for file in bridge.js glass.css; do
        echo "let ${file%.*}Source = ###\"\"\""
        cat "$src/$file"
        echo '"""###'
    done
} > "$out/Resources.swift"
xcrun clang -target "$target" -isysroot "$sdk" -fobjc-arc -c "$src/Entry.m" -o "$out/Entry.o"
swiftc() { xcrun swiftc -target "$target" -sdk "$sdk" -swift-version 5 -O \
    -module-name MagpieViews "$src"/*.swift "$out/Resources.swift" "$@"; }
if [ "${1:-}" = test ]; then
    swiftc -D MAC_CHECK "$src"/Tests/*.swift "$out/Entry.o" -o "$out/check"
    exec "$out/check"
fi
swiftc -whole-module-optimization -emit-object -o "$out/Views.o"
version=${MAGPIE_MAC_VERSION:-0.2.0}
case "$version" in *[!0-9.]*) echo "Invalid Mac version" >&2; exit 1;; esac
printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || exit 1
if [ -x dist/go/bin/go ]; then PATH="$PWD/dist/go/bin:$PATH"; export PATH; fi
export CGO_CFLAGS=-mmacosx-version-min=12.0 CGO_LDFLAGS=-mmacosx-version-min=12.0
# Go invokes clang as its external linker. Use relative object paths so a
# checkout in a folder with spaces works too.
runtime="$(dirname "$(xcrun -f swiftc)")/../lib/swift/macosx"
# Go caches linked executables by linker arguments, without hashing the
# contents of foreign objects. Make a frontend change invalidate that cache.
digest=$(cat "$out/Entry.o" "$out/Views.o" | shasum -a 256 | cut -c1-24)
object="$out/Views-$digest.o"
mv "$out/Views.o" "$object"
trap 'rm -f "$object"' EXIT
flags="-L$runtime $out/Entry.o $object -L$sdk/usr/lib/swift -framework SwiftUI -framework AppKit -framework WebKit"
go build -overlay="$out/update/overlay.json" -tags 'production grpcnotrace' -trimpath \
    -ldflags "-s -w -X main.version=$version -extldflags '$flags'" -o "$out/magpie" .
app=dist/magpie.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$out/magpie" "$app/Contents/MacOS/magpie"
cp build/darwin/magpie.icns build/darwin/Assets.car THIRD_PARTY_NOTICES "$app/Contents/Resources/"
sed "s/@VERSION@/$version/g" build/darwin/Info.plist > "$app/Contents/Info.plist"
codesign --force --sign - --options runtime --entitlements build/darwin/magpie.entitlements "$app"
codesign --verify --strict --deep "$app"
echo "$PWD/$app"

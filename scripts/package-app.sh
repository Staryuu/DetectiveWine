#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
module="${1:?Usage: bash scripts/package-app.sh /path/to/signed/ntdll.so}"
destination="${2:-$root/build/dist}"
module="$(cd "$(dirname "$module")" && pwd)/$(basename "$module")"
driver="$(dirname "$module")/winemac.so"
codesign --verify "$module"
codesign --verify "$driver"
driver_checksum="$(shasum -a 256 < "$driver" | cut -d ' ' -f 1)"
checksum="$(shasum -a 256 < "$module" | cut -d ' ' -f 1)"
mkdir -p "$destination"
cd "$destination"
app="$PWD/DetectiveWine.app"
[[ ! -e "$app" ]] || { echo "DetectiveWine.app already exists in $PWD." >&2; exit 1; }

stage="$(mktemp -d "$PWD/package.XXXXXX")"
trap 'rmdir "$stage" 2>/dev/null || true' EXIT
built_app="$stage/DetectiveWine.app"
patch="$built_app/Contents/Resources/Patches/rosetta-register-nop"
mkdir -p "$built_app/Contents/MacOS" "$patch" "$root/build/module-cache"

xcrun swiftc -module-cache-path "$root/build/module-cache" -O -target arm64-apple-macos15.0 \
    "$root/app/DetectiveWine.swift" "$root/app/PatchStore.swift" \
    -o "$built_app/Contents/MacOS/DetectiveWine"
x86_64-w64-mingw32-gcc -Os -s -Wall "$root/app/GPUInfo.c" -o "$built_app/Contents/Resources/GPUInfo.exe" -ldxgi
# Auto Close shortcuts use the helper's content hash, so omit the build timestamp.
x86_64-w64-mingw32-gcc -Os -s -Wall -mwindows -Wl,--no-insert-timestamp "$root/app/PreviewOptions.c" -o "$built_app/Contents/Resources/PreviewOptions.exe" -lole32 -luuid
cp "$root/app/Info.plist" "$built_app/Contents/Info.plist"
if [[ -n "${DETECTIVEWINE_VERSION:-}" ]]; then
    plutil -replace CFBundleShortVersionString -string "$DETECTIVEWINE_VERSION" "$built_app/Contents/Info.plist"
fi
cp "$root/LICENSE" "$root/THIRD_PARTY_NOTICES.md" "$root/patches/COPYING.LIB" "$built_app/Contents/Resources/"
cp "$module" "$patch/ntdll.so"
cp "$driver" "$patch/winemac.so"
printf '{
  "id": "rosetta-register-nop",
  "name": "Rosetta Register NOP",
  "crossoverBuild": "26.3.0.39832",
  "modules": [{
    "file": "ntdll.so",
    "destination": "Contents/SharedSupport/CrossOver/lib/wine/x86_64-unix/ntdll.so",
    "sha256": "%s"
  }, {
    "file": "winemac.so",
    "destination": "Contents/SharedSupport/CrossOver/lib/wine/x86_64-unix/winemac.so",
    "sha256": "%s"
  }]
}\n' "$checksum" "$driver_checksum" > "$patch/manifest.json"
codesign --force --sign - "$built_app"
codesign --verify "$built_app"
mv "$built_app" "$app"
printf '%s\n' "$app"

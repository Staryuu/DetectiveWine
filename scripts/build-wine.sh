#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
build_dir="${1:-$root/build}"
version=26.3.0
checksum=ac99c8ca4b3848f3e81784135f023df266b61c2345726ea55a50b3e030dd6872

[[ "$(uname -m)" == arm64 ]] || { echo "An Apple Silicon Mac is required." >&2; exit 1; }
export PATH="/opt/homebrew/opt/bison/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET=15.0

mkdir -p "$build_dir/obj"
cd "$build_dir"
archive="crossover-sources-$version.tar.gz"
if [[ ! -f "$archive" ]]; then
    curl -fL --retry 2 "https://media.codeweavers.com/pub/crossover/source/$archive" -o "$archive.part"
    printf '%s  %s\n' "$checksum" "$archive.part" | shasum -a 256 -c
    mv "$archive.part" "$archive"
fi
printf '%s  %s\n' "$checksum" "$archive" | shasum -a 256 -c
[[ -f sources/wine/configure ]] || tar xzf "$archive" sources/wine

for source_patch in "$root/patches/rosetta-register-nop.patch" "$root/patches/local-wine-loader.patch" "$root/patches/cpu-name.patch" "$root/patches/gpu-name.patch" "$root/patches/disable-browser.patch" "$root/patches/auto-close-launcher.patch"; do
    if ! patch -d sources/wine -p1 -R -f --dry-run < "$source_patch" >/dev/null 2>&1; then
        patch -d sources/wine -p1 -f < "$source_patch"
    fi
done

cd obj
if [[ ! -f Makefile ]]; then
    CC='clang -arch x86_64' CXX='clang++ -arch x86_64' OBJC='clang -arch x86_64' \
        ../sources/wine/configure --build=x86_64-apple-darwin --host=x86_64-apple-darwin \
        --enable-archs=x86_64 --disable-tests --without-x --without-freetype --without-gnutls \
        --without-sdl --without-vulkan --without-krb5 --without-gstreamer --without-gphoto \
        --without-sane --without-pcap --without-usb --without-cups --without-coreaudio
fi
# win32u is only a link dependency. CrossOver supplies the runtime copy.
make 'CFLAGS=-O2 -DSONAME_LIBVULKAN=\"libMoltenVK.dylib\"' dlls/win32u/vulkan.o
make -j "$(sysctl -n hw.ncpu 2>/dev/null || echo 4)" dlls/ntdll/ntdll.so dlls/winemac.drv/winemac.so

cd ..
mkdir -p payload
for module in obj/dlls/ntdll/ntdll.so obj/dlls/winemac.drv/winemac.so; do
    replacement="payload/$(basename "$module")"
    cp "$module" "$replacement"
    install_name_tool -add_rpath '@loader_path/../../../lib64' "$replacement"
    codesign --force --sign - "$replacement"
done
bash "$root/scripts/package-app.sh" "$PWD/payload/ntdll.so" "$PWD/dist"

# DetectiveWine

**Patch for Silver Palace** on Apple Silicon Macs running CrossOver.

**DetectiveWine does not bypass, disable, or modify Silver Palace's anti-cheat.** The bundled patch adapts Wine's handling of a valid x86 instruction that Rosetta incorrectly reports as illegal. Silver Palace still starts through its official launcher, including its normal ACE initialization.

## Run Silver Palace

1. Open `build/dist/DetectiveWine.app`, then select the bottle that already contains Silver Palace. Choose **Steam** for the installation tested here.
2. Leave **Rosetta Register NOP** enabled, then click **Prepare Patch**.
3. Click **Open Launcher**, then click **Start** in the official Silver Palace launcher.

The app scans standard CrossOver bottle folders and the configured bottle path. **Choose Bottle Folder…** lets you select a bottle elsewhere. DetectiveWine prepares a local copy of the CrossOver runtime for each enabled combination of patches. The selected bottle is used directly, so downloads and saves stay in that bottle.

The bundled patch targets **CrossOver 26.3.0 build 39832** on Apple Silicon with Rosetta 2. The native app requires macOS 15 or later. Close any existing Silver Palace session before testing a different runtime.

## Add a patch package

Use **Import Package…** to select a folder containing `manifest.json` and the files it lists. A package replaces existing Wine modules in the locally prepared CrossOver runtime. Use only packages you trust, since loaded modules execute with your account's permissions.

```json
{
  "id": "example-wine-update",
  "name": "Example Wine Update",
  "crossoverBuild": "26.3.0.39832",
  "modules": [
    {
      "file": "example.dll",
      "destination": "Contents/SharedSupport/CrossOver/lib/wine/x86_64-windows/example.dll",
      "sha256": "<64 hex characters from shasum -a 256>"
    }
  ]
}
```

Sign Mach-O `.so` files before computing the checksum. After import, choose the packages to enable and click **Prepare Patch** again. If two changes affect the same module, merge them in the Wine source and build that module once. Packages and prepared runtimes are kept in `~/Library/Application Support/DetectiveWine`.

## Build

```sh
bash scripts/build-wine.sh
```

Building requires Xcode Command Line Tools, GNU Bison 3, and MinGW-w64. To rebuild only the native app with an existing signed payload:

```sh
bash scripts/package-app.sh /path/to/ntdll.so
```

- `app/` contains the native SwiftUI interface and patch handling.
- `patches/` contains the Wine source patch and its [LGPL license](patches/COPYING.LIB).
- `scripts/` contains the build and packaging scripts.
- `build/dist/` contains the generated app.

## Test status

The bundled patch previously opened the official launcher and reached the Silver Palace client on this Mac. The client also downloaded and installed its startup hotfix. Full gameplay has not been verified.

## Credits

- **stoicswe and the Endfield FineWine contributors** documented the Rosetta instruction fault that served as a reference for DetectiveWine. [Endfield FineWine](https://github.com/stoicswe/Endfield_FineWine)
- **The Wine project and CodeWeavers** developed the compatibility runtime and published the CrossOver source used to build the Wine patch. [Wine](https://www.winehq.org/) · [CrossOver source code](https://www.codeweavers.com/crossover/source)

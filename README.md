# DetectiveWine

Experimental CrossOver compatibility patch for Silver Palace on Apple Silicon Macs.

> [!WARNING]
> **Experimental build.** The Silver Palace client reached the title screen and completed the in-game pre-download. Gameplay has not been tested ahead of the December 14, 2026 global launch. [Official launch announcement](https://www.youtube.com/watch?v=oreTsIkfwq0)

## Disclaimer

> [!IMPORTANT]
> **DetectiveWine does not bypass, disable, or modify Silver Palace's anti-cheat.** The bundled patch corrects Wine's handling of a valid x86 NOP that Rosetta incorrectly reports as an illegal instruction. The game still starts through the official Silver Palace launcher and initializes ACE normally.

## Requirements

- Apple Silicon Mac with macOS 15 or later and Rosetta 2
- Silver Palace installed in a CrossOver bottle

Tested on CrossOver 26.3.0, build 39832.

## Build

Building from source requires Xcode Command Line Tools, GNU Bison 3, MinGW-w64, and internet access for the initial CodeWeavers source download.

```bash
bash scripts/build-wine.sh
open build/dist/DetectiveWine.app
```

To rebuild just the app with an existing signed Wine module, run `bash scripts/package-app.sh /path/to/ntdll.so`.

## Release

Add a `## [X.Y.Z]` section with the release notes to [Changelog.md](Changelog.md) and push it to GitHub. Open **Actions → Release DetectiveWine → Run workflow** and enter `X.Y.Z`. The workflow publishes tag `vX.Y.Z` with that section as the release notes, a macOS app ZIP, and the patched Wine sources.

## Install and run

1. Open **DetectiveWine** and select the CrossOver bottle where Silver Palace is installed.
2. Click **Install Patch** or **Update Patch**. DetectiveWine configures the selected bottle to use the patched Wine runtime for its apps. Updating removes the shortcut created by older DetectiveWine versions.
3. Reopen the bottle’s apps and use the original **Silver Palace** shortcut in CrossOver or Finder.
4. Click **Start** in the official Silver Palace launcher.

DetectiveWine uses the selected bottle directly. Bottles with the same patch configuration share the local Wine runtime.

## Remove the patch

Close the bottle’s apps, select its bottle in DetectiveWine, and click **Remove Patch** to restore the previous Wine configuration.

## Preview

Silver Palace **1.0.0.17** on Apple Silicon after the in-game pre-download.

![Silver Palace title screen with the Click to Start prompt](docs/images/silver-palace-title-screen.png)

## Additional patch packages

Open **Additional Patch Packages**, then use **Import Package…** to select a folder containing a `manifest.json` and the files it lists. Use patches from trusted sources, since Wine loads these modules with your account's permissions. Sign Mach-O `.so` files before computing their SHA-256 checksums.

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

Select your packages and click **Update Patch**. If two packages replace the same module, merge the changes in the Wine source and build that module once.

## Contributing

For compatibility reports, include the Mac model, macOS and CrossOver versions, Silver Palace version, and relevant startup logs. Wine source patches live in `patches/`.

## Credits

- Rosetta research by stoicswe and the [Endfield FineWine contributors](https://github.com/stoicswe/Endfield_FineWine).
- Wine runtime and [CrossOver source](https://www.codeweavers.com/crossover/source) by Wine and CodeWeavers.

## License

- DetectiveWine code and documentation use the [MIT license](LICENSE).
- The Wine module and patches use the [GNU LGPL v2.1 or later](patches/COPYING.LIB).
- Other resources retain their own terms. See [third-party notices](THIRD_PARTY_NOTICES.md).

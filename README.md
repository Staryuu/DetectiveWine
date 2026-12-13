# DetectiveWine

Experimental CrossOver compatibility patch for Silver Palace on Apple Silicon Macs.

> [!WARNING]
> **Experimental build.** The Silver Palace client reached the title screen and completed the in-game pre-download. Gameplay has not been tested ahead of the December 14, 2026 global launch. 
## Features

- Rosetta startup crash fix
- Original Silver Palace shortcut support
- Metal HUD for FPS and GPU timing
- Per-bottle patch installation, updates, and removal

## Disclaimer

> [!IMPORTANT]
> **DetectiveWine does not bypass, disable, or modify Silver Palace's anti-cheat.** The bundled patch corrects Wine's handling of a valid x86 NOP that Rosetta incorrectly reports as an illegal instruction. The game still starts through the official Silver Palace launcher and initializes ACE normally.

## Requirements

- Apple Silicon Mac with macOS 15 or later and Rosetta 2
- Silver Palace installed in a CrossOver bottle

Tested on CrossOver 26.3.0, build 39832. Other 26.3.0 builds require confirmation before installation. If apps fail to start, use **Remove Patch** to restore the previous bottle configuration.

## Build

Building from source requires Xcode Command Line Tools, GNU Bison 3, MinGW-w64, and internet access for the initial CodeWeavers source download.

```bash
bash scripts/build-wine.sh
open build/dist/DetectiveWine.app
```

To rebuild just the app with an existing signed Wine module, run `bash scripts/package-app.sh /path/to/ntdll.so`.


## Install and run

1. Open **DetectiveWine** and select the CrossOver bottle where Silver Palace is installed.
2. Close the bottle’s apps. To use a different CrossOver copy, click **Choose CrossOver…** and select its .app bundle (version 26.3.0). DetectiveWine remembers the path for this bottle.
3. Click **Install Patch** or **Update Patch**. DetectiveWine configures the selected bottle to use the patched Wine runtime for its apps. Updating removes the shortcut created by older DetectiveWine versions.
4. Click **Open CrossOver** and use the original **Silver Palace** shortcut in the selected copy.
5. Click **Start** in the official Silver Palace launcher.

DetectiveWine checks the default launcher location and the installation paths registered in the bottle, including mapped drives. If the launcher is on an external drive, connect it and refresh the bottle list.

DetectiveWine uses the selected bottle directly. Switching copies requires **Update Patch**. Each CrossOver path has its own runtime cache. The selected app is copied and stays unchanged.

## Metal HUD

Close the bottle’s apps, select **Show Metal HUD** in DetectiveWine, then click **Install Patch** or **Update Patch**. Restart the bottle to see FPS and GPU time in Metal apps. The setting applies to the entire bottle. To turn it off, clear the checkbox and update the patch again.

## Remove the patch

Close the bottle’s apps, select its bottle in DetectiveWine, and click **Remove Patch** to restore the previous Wine configuration.

## Preview

Silver Palace **1.0.0.17** on Apple Silicon after the in-game pre-download.

![Silver Palace title screen with the Click to Start prompt](docs/images/silver-palace-title-screen.png)

## Contributing

For compatibility reports, include the Mac model, macOS and CrossOver versions, Silver Palace version, and relevant startup logs. Wine source patches live in `patches/`.

## Credits

- Rosetta research by stoicswe and the [Endfield FineWine contributors](https://github.com/stoicswe/Endfield_FineWine).
- Wine runtime and [CrossOver source](https://www.codeweavers.com/crossover/source) by Wine and CodeWeavers.

## License

- DetectiveWine code and documentation use the [MIT license](LICENSE).
- The Wine module and patches use the [GNU LGPL v2.1 or later](patches/COPYING.LIB).
- Other resources retain their own terms. See [third-party notices](THIRD_PARTY_NOTICES.md).

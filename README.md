# DetectiveWine

Experimental CrossOver compatibility patch for Silver Palace on Apple Silicon Macs.

> [!WARNING]
> **Experimental build.** Silver Palace ran in-game on an Apple M3 Pro with graphics set to **Ultra**. [View the in-game screenshot](#preview).

## Features

- Rosetta startup crash fix
- Original Silver Palace shortcut support
- [Optimize GPU Memory](FEATURES.md#optimize-gpu-memory) reports a 4 GiB local budget to D3DMetal apps in the selected bottle. 
- [Auto Close Launcher](FEATURES.md#auto-close-launcher) requests a normal launcher exit after 30 seconds.
- [Disable Internal Browser](FEATURES.md#disable-internal-browser) for Silver Palace
  - **Pros** — Removes three browser processes that used about 1 GB combined in testing, including compressed memory. Graphics settings stay unchanged.
  - **Cons** — Gacha history becomes unavailable. Other in-game web pages may also stop working. Actual RAM savings vary.
- [Metal HUD](FEATURES.md#metal-hud) for FPS and GPU timing
- [CPU and GPU display names](FEATURES.md#cpu-and-gpu-display-names) with three optional presets
- Per-bottle patch installation, updates, and removal

## Troubleshooting

See the [experimental ray tracing notes](docs/ray-tracing.md) for the Silver Palace shader compilation crash at 19%, manual settings and rollback steps.

## Disclaimer

> [!IMPORTANT]
> **DetectiveWine does not bypass, disable, or modify Silver Palace's anti-cheat.** The bundled patch corrects Wine's handling of a valid x86 NOP that Rosetta incorrectly reports as an illegal instruction. The game still starts through the official Silver Palace launcher and initializes ACE normally.

## Requirements

- Apple Silicon Mac with macOS 15 or later. The Intel runtime patch requires Rosetta 2.
- Silver Palace installed in a CrossOver bottle

**CrossOver Preview and ARM64 bottles** support [Optimize GPU Memory, Metal HUD, Auto Close Launcher and Disable Internal Browser](FEATURES.md#crossover-preview-and-arm64). DetectiveWine selects Preview automatically for ARM64. For an Intel bottle, select Preview with **Choose CrossOver…**. Open **Additional**, select your options, click **Apply Settings** and restart the bottle. This mode skips all Wine patch packages.

**Intel runtime patch** tested on CrossOver 26.3.0, build 39832. Other 26.3.0 builds require confirmation before installation. If apps fail to start, use **Remove Patch** to restore the previous bottle configuration.

## Build

Building from source requires Xcode Command Line Tools, GNU Bison 3, MinGW-w64, and internet access for the initial CodeWeavers source download.

```bash
bash scripts/build-wine.sh
open build/dist/DetectiveWine.app
```

To rebuild just the app with signed `ntdll.so` and `winemac.so` in the same directory, run `bash scripts/package-app.sh /path/to/ntdll.so`.

## Install and run the Intel runtime patch

1. Open **DetectiveWine** and select the CrossOver bottle where Silver Palace is installed.
2. Close the bottle’s apps. To use a different CrossOver copy, click **Choose CrossOver…** and select its .app bundle (version 26.3.0). DetectiveWine remembers the path for this bottle.
3. Review optional settings under **Additional**. Click **Install Patch** or **Update Patch**. DetectiveWine configures the selected bottle to use the patched Wine runtime for its apps. Updating removes the shortcut created by older DetectiveWine versions.
4. Click **Open CrossOver** and use the original **Silver Palace** shortcut in the selected copy.
5. Click **Start** in the official Silver Palace launcher.

DetectiveWine checks the default launcher location and the installation paths registered in the bottle, including mapped drives. If the launcher is on an external drive, connect it and refresh the bottle list.

DetectiveWine uses the selected bottle directly. Switching copies requires **Update Patch**. Each CrossOver path has its own runtime cache. The selected app is copied and stays unchanged.

### Runtime cache in 0.1.4b

Click **Update Patch** once for each Intel bottle upgraded from 0.1.3. DetectiveWine applies a local ad-hoc signature to the patched copy and verifies it before switching the bottle. This does not notarize the copy or guarantee that Gatekeeper will accept it. Launch through the original CrossOver app.

After a successful patch install, update or removal, DetectiveWine automatically moves unused runtime copies to Trash. It checks known bottle configurations and running processes first. Close bottle apps, connect external drives and add unlisted bottles with **Choose Bottle Folder** before patching. DetectiveWine cannot detect references in unknown bottles. If cleanup fails, the bottle changes remain in effect.

Preview stores the Auto Close helper and original Windows shortcut under `C:\DetectiveWine` inside the bottle. Keep these files in place until you turn off Auto Close and apply settings. Runtime cleanup leaves them in place.

## Remove the patch

Close the bottle’s apps, select its bottle in DetectiveWine, and click **Remove Patch** to restore the previous Wine configuration.

## Preview

Silver Palace on **M3 Pro** with **Ultra** graphics. The Metal HUD shows **42.35 FPS** at **1512 × 982** at the moment of capture.

![Silver Palace running on M3 Pro with the Metal HUD visible in the upper right](docs/images/silver-palace-m3-pro-ultra.png)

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

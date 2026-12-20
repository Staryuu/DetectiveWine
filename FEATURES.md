# DetectiveWine features

Select your Silver Palace bottle in DetectiveWine and close all apps in that bottle before changing settings. Open the **Additional** tab to combine options. The **Patch** tab contains the CrossOver selection and patch packages. You can install, update or remove the patch from either tab.

## CrossOver Preview and ARM64

Refresh the bottle list after converting a bottle. DetectiveWine reads `WineArch` from `cxbottle.conf` and marks ARM64 bottles in the sidebar. It remembers separate CrossOver paths for Intel and ARM64. Selecting CrossOver Preview on either architecture enables **Optimize GPU Memory**, **Show Metal HUD**, **Auto Close Launcher** and **Disable Internal Browser** without installing a Wine runtime. Mask CPU & GPU still requires the Intel Wine modules.

If the bottle still has an old DetectiveWine runtime, use **Remove Settings** and restart the bottle first. Select D3DMetal in Preview, choose your options under **Additional**, click **Apply Settings**, then restart the bottle. Use **Remove Settings** to undo the changes.

Use the original **Silver Palace** shortcut inside CrossOver Preview. Auto Close updates the Windows Start Menu shortcut so the helper opens a saved copy of the original shortcut. Turning Auto Close off restores the original shortcut. It waits for the game, verifies the launcher is its parent directly or through SilverPalaceClient.exe, then requests a normal exit after 30 seconds. Opening Launcher.exe directly skips the helper. If a launcher update replaces the Windows shortcut, refresh DetectiveWine and click **Apply Settings** again.

Disable Internal Browser uses Wine’s per-application `libcef` override for `SilverPalaceClient-Win64-Shipping.exe`. It preserves existing overrides. Turning the option off removes the managed override. The browser limitations below apply to both architectures.

## Optimize GPU Memory (experimental)

Select D3DMetal in CrossOver, then enable **Optimize GPU Memory (4 GiB)** in DetectiveWine. Click **Install Patch** or **Update Patch** and restart the bottle. This option is off by default.

DetectiveWine runs a bundled DXGI helper through the selected CrossOver copy to read the adapter details. It creates a `gpuinfo` file in the bottle that reports a 4 GiB local video memory budget to all D3DMetal apps there. The shared memory budget stays unchanged. Actual Metal allocations can exceed the reported budget.

If textures look blurry, clear the option, click **Update Patch** and restart the bottle. Disabling the option or removing the patch deletes only the unchanged `gpuinfo` created by DetectiveWine. Existing custom files and edited profiles are preserved.

## Auto Close Launcher

Select **Auto Close Launcher (may save ~650 MB)**, click **Install Patch** or **Update Patch**, then restart the bottle. Start Silver Palace from the official launcher as usual. This option is off by default.

After the game initializes its window system, DetectiveWine waits 30 seconds. The next time the game processes window events, the patch asks the launcher that started it to close. It skips the request if it cannot verify the parent process. It never forces an exit or sends a close request to a monitor.

In a manual test, the launcher, its monitor, and the small startup client exited together. Their combined memory footprint was 668 MB, including compressed memory. The main game and its monitor kept running. Actual RAM savings vary.

Reopen the launcher to access its settings or start another session. If the launcher shows a confirmation prompt, it may stay open until you respond. To keep it open in future sessions, clear the checkbox, click **Update Patch**, and restart the bottle.

## Disable Internal Browser

> [!WARNING]
> Gacha history will be unavailable. Other in-game web pages may stop working.

| Pros                                                                                                 | Cons                                                                   |
| ---------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Skips three `EpicWebHelper.exe` processes with a combined memory footprint of about 1 GB in testing. | Gacha history is unavailable and other in-game pages may fail to open. |

**How we measured it** — On an 18 GB M3 Pro, macOS reported 1,027 MB across the three browser processes, including 808 MB of compressed memory in one sample. With the option enabled, none of those processes started. The drop in Activity Monitor’s **Memory Used** can be smaller than 1 GB.

Select **Disable Internal Browser (may save ~1 GB RAM)**, click **Install Patch** or **Update Patch**, then restart the bottle and open Silver Palace from its usual shortcut. Only the game client skips Chromium (CEF). The launcher and other apps keep their browsers.

To restore the browser, clear the checkbox, click **Update Patch**, and restart the bottle.

## Metal HUD

1. Select **Show Metal HUD (FPS and GPU time)**.
2. Click **Install Patch** or **Update Patch**.
3. Restart the bottle and open a Metal app to see its frame rate (FPS) and GPU time.

To hide the HUD, clear the checkbox, click **Update Patch**, and restart the bottle.

## CPU and GPU display names

**Mask CPU & GPU** changes the names shown in the Silver Palace launcher. This may prevent the **System Configuration Notice** warning. RAM, VRAM, hardware IDs, and actual hardware capabilities stay the same.

1. Select **Mask CPU & GPU** and click **Confirm**.
2. Choose a preset from the dropdown.
3. Click **Install Patch** or **Update Patch**, then restart the bottle.

| Preset      | Wine CPU name                     | Wine and D3DMetal GPU name                        |
| ----------- | --------------------------------- | ------------------------------------------------- |
| Minimum     | Intel Core i7-8700                | NVIDIA GeForce GTX 1060                           |
| Recommended | Intel Core i7-12700               | NVIDIA GeForce RTX 3060                           |
| Extreme     | AMD Ryzen Threadripper PRO 9995WX | NVIDIA RTX PRO 6000 Blackwell Workstation Edition |

Wine reports the GPU name through its Mac display driver and WMI. Apps that read CPUID or query the hardware directly may show different names. The website’s **Trusted Device** page still shows `VirtualApple`.

To restore the default names, clear **Mask CPU & GPU**, click **Update Patch**, and restart the bottle. Wine will use the CPU name reported by Rosetta, such as `VirtualApple @ 2.50GHz`.

[Back to installation instructions](README.md#install-and-run)

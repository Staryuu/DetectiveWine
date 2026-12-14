# DetectiveWine features

Select your Silver Palace bottle in DetectiveWine and close all apps in that bottle before changing settings. You can combine these options. The Metal HUD and hardware names apply to the entire bottle.

## Disable Internal Browser

> [!WARNING]
> Gacha history will be unavailable. Other in-game web pages may stop working.

| Pros                                                                                                 | Cons                                                                       |
| ---------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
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

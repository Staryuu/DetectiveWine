# DetectiveWine features

Select your Silver Palace bottle in DetectiveWine and close all apps in that bottle before changing settings. Both options apply to the entire bottle. You can use them together.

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

| Preset | Wine CPU name | Wine and D3DMetal GPU name |
| --- | --- | --- |
| Minimum | Intel Core i7-8700 | NVIDIA GeForce GTX 1060 |
| Recommended | Intel Core i7-12700 | NVIDIA GeForce RTX 3060 |
| Extreme | AMD Ryzen Threadripper PRO 9995WX | NVIDIA RTX PRO 6000 Blackwell Workstation Edition |

Wine reports the GPU name through its Mac display driver and WMI. Apps that read CPUID or query the hardware directly may show different names. The website’s **Trusted Device** page still shows `VirtualApple`.

To restore the default names, clear **Mask CPU & GPU**, click **Update Patch**, and restart the bottle. Wine will use the CPU name reported by Rosetta, such as `VirtualApple @ 2.50GHz`.

[Back to installation instructions](README.md#install-and-run)

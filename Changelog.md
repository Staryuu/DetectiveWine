# Changelog

## [0.1.3]

- Add **Disable Internal Browser** for Silver Palace. In testing, this skipped three browser processes with a combined memory footprint of about 1 GB, including compressed memory. Actual savings vary. Gacha history will be unavailable and other in-game web pages may stop working.
- Bring **Mask CPU & GPU** from the 0.1.2b beta to the stable release. Choose **Minimum**, **Recommended**, or **Extreme** to change the hardware names shown in the launcher. This may prevent the **System Configuration Notice** warning.

## [0.1.2b] - Beta

This beta adds **Mask CPU & GPU**. macOS still reports version **0.1.2 (build 3)**.

- Choose **Minimum**, **Recommended**, or **Extreme** to change the CPU and GPU names shown in the Silver Palace launcher. This may prevent the **System Configuration Notice** warning.

## [0.1.2]

- Detect the Silver Palace launcher in custom folders and on mapped drives using the bottle’s registry.
- Allow patch installation on other CrossOver 26.3.0 builds after confirmation. Build 39832 remains the tested build.
- Keep a separate patched runtime for each CrossOver build.

## [0.1.1]

- Add a **Show Metal HUD** toggle for each CrossOver bottle to display FPS and GPU time.

## [0.1.0]

- Apply the compatibility patch to the selected CrossOver bottle so Silver Palace can start from its original shortcut.
- Repair Rosetta's register NOP handling and keep the game's child processes on the patched Wine runtime.
- Support CrossOver 26.3.0, build 39832, on Apple Silicon.

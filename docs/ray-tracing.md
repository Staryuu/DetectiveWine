# Silver Palace ray tracing experiments

DetectiveWine 0.1.3b does not apply ray tracing settings. These notes document a manual workaround tested on 16 December 2026. Leave ray tracing off for normal play if stability is the priority.

## Startup crash at 19%

**The first successful launch followed the addition of `r.ShaderPipelineCache.Enabled=0` under `[SystemSettings]` in Engine.ini.** This disables Unreal’s pipeline file cache for that run. It leaves the cache files on disk. Compiling pipelines during gameplay can cause stutter.

On an Apple M3 Pro with CrossOver 26.3.0, D3DMetal from GPTK 4 beta 4 and DXR Tier 1.1, Silver Palace repeatedly crashed 30–35 seconds into shader compilation. Unreal Engine 5.4.1 reported `E_INVALIDARG` at `D3D12RayTracing.cpp:847` in `CreateStateObject` for `LumenReflectionHardwareRayTracingRGS`, export `RayGen_4aeadfa56cb21d30`.

Changing the Metal backend or requesting inline RT alone still produced this crash. With the pipeline file cache disabled, both inline and full pipeline configurations reached the open world. One possible explanation is that startup precompilation requested an incompatible shader variant. The tests did not isolate the cache switch by itself or establish a root cause. A later scene could still request the same shader.

## Reproduce the Balanced test manually

Use an M3 or newer Mac with hardware ray tracing and verify DXR 1.1 in the selected D3DMetal bottle. Only the M3 Pro was tested. Run the game once to generate its user settings, then close the game and launcher.

1. Locate `Silver Palace/SilverPalace/Saved/Config/WindowsClient/` inside the Silver Palace launcher installation. Back up **Engine.ini** and **GameUserSettings.ini** outside the game directory. Record the original RT toggle.
2. In **GameUserSettings.ini**, set the existing `r.RayTracing.EnableinGame=True` under `[RayTracing]`. The test used `sg.RayTracingQuality=3` and `sg.ReflectionQuality=2`.
3. Add the following to **Engine.ini**. If `[SystemSettings]` already exists, merge the keys into it once and keep a record of any previous values. The test changed only user settings. No extra DLL or executable changes were needed.

```ini
[SystemSettings]
r.ShaderPipelineCache.Enabled=0
r.RayTracing.AllowInline=1
r.RayTracing.AllowPipeline=1
r.Lumen.HardwareRayTracing=1
r.Lumen.HardwareRayTracing.Inline=1
r.Lumen.HardwareRayTracing.LightingMode=2
r.Lumen.HardwareRayTracing.HitLighting.Allowed=1
r.Lumen.Reflections.HardwareRayTracing=1
r.ReflectionMethod=1
r.Lumen.Reflections.Allow=1
r.Lumen.Reflections.DownsampleFactor=2
r.Lumen.Reflections.ScreenTraces=0
r.Lumen.Reflections.HardwareRayTracing.Hybrid.Allow=0
r.Lumen.Reflections.BilateralFilter=0
r.Lumen.Reflections.ScreenSpaceReconstruction.KernelRadius=1
r.Lumen.Reflections.Temporal.MaxFramesAccumulated=4
r.Lumen.HardwareRayTracing.HitLighting.DirectLighting=1
r.Lumen.HardwareRayTracing.HitLighting.Skylight=0
r.Lumen.HardwareRayTracing.HitLighting.ReflectionCaptures=1
r.Lumen.Reflections.HardwareRayTracing.IndirectDiffuseLumenGIVolume=1
r.Streaming.MipBias=1
```

4. Use the official launcher and click **Start**. Check that shader compilation passes 19%, then load the open world and compare the same mirror from the same position. Reaching the login screen alone does not confirm that every RT effect works.

## Return to non-RT

The experiment restored the INI settings about 65 seconds after detecting game startup. **Manual edits persist until you revert them.** Close the game and launcher, remove the added keys and restore any previous values. Set `r.RayTracing.EnableinGame=False` in GameUserSettings.ini for non-RT. If no unrelated settings changed, restoring both original backups also works when RT was originally off. Check the toggle again after exiting because the game can rewrite it.

## Mirror quality and performance

- Full-resolution reflections, Hit Lighting and disabling screen traces improved detail. Reducing spatial filtering and limiting accumulation to four frames made the character clearer. Some noise or flicker may remain.
- With `r.Lumen.HardwareRayTracing.HitLighting.Skylight=1`, the room became more visible but indoor reflections looked blue under warm lighting. Setting it to `0` removed the blue cast and left the mirror dark.
- Balanced kept the indoor lighting settings, changed `DownsampleFactor` from 1 to 2 and added `r.Streaming.MipBias=1`. The tester saw similar mirror detail. Other textures may soften.

| Configuration | Reported memory | Reported FPS with frame generation |
| --- | ---: | ---: |
| RT off | ~14 GB | Unrecorded |
| Indoor | ~16 GB | ~30 |
| Balanced | 15.77 GB | 30–40 |

These are short user observations at 1512 × 982. They do not establish a memory limit, a repeatable speedup or long-term stability.

## Diagnostic evidence

An earlier capture reported 10 failures out of 117 calls, all in Lumen Reflection or Visualize ray-generation shaders. All failures had SFI0 bit `0x4`. Changing just that bit in a synthetic shader did not reproduce the error. Missing UAV bindings did reproduce the HRESULT in standalone tests, but the failing game shader’s bindings were not verified. There is no basis here for stripping shader flags or expanding the game’s root signature.

[Return to DetectiveWine](../README.md)

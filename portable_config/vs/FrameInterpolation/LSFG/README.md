# LSFG 3.1 and LSFG 4

HyperMPV's `mpv.exe` generates frames inside its own renderer; this folder is the
VapourSynth version of the same thing, used as a fallback and by Upscale Bridge.
`jub_lsfg.interpolate(clip, 2, version="4")` selects LSFG 4, which needs Lossless
Scaling 3.3 or newer. The default here is 3.1. The notes below were written for 3.1.

# LSFG 3.1 inside desktop PlayKit MPV

Open **Frame Interpolation > LSFG 3.1** in the desktop MPV menu after reopening
MPV. Choose **x1** to disable this filter, or **x2 / x3 / x4** for generated video
frames. At 23.976 fps those modes produce 47.952 / 71.928 / 95.904 fps. Selecting
another LSFG mode replaces the previous LSFG filter. x1 removes only LSFG;
other selected PlayKit filters remain active.

This is a VapourSynth video filter inside the existing MPV executable. It does
not capture a desktop window, interpolate subtitles/OSD, or replace MPV. Both
upscaling and interpolation consume GPU resources; no real-time guarantee is
made for every combined 4K/8K recipe. The current video adapter supports SDR
CFR RGB/YUV inputs; HDR is rejected explicitly. It keeps the source raster and
format. Original frames are preserved; generated frames use float16 RGB GPU
staging before conversion back to the source matrix/range and bit depth.

The host uses shaders from the user's owned installation at:
`C:\Program Files (x86)\Steam\steamapps\common\Lossless Scaling\Lossless.dll`.
`LosslessScaling.dll` is the managed app component; `Lossless.dll` contains the
required shaders. No proprietary DLL or shader bytes are copied into this
package. Set the `JUB_LSFG_DLL` environment variable for a different installation.

The Windows backend is GPL-3.0-or-later source from
[56TR/lsfg-vk-windows](https://github.com/56TR/lsfg-vk-windows), informed by the
[LSFG-Android project](https://github.com/FrankBarretta/LSFG-Android).
The complete local source and changes are retained under the Bridge workspace:
`pc/native/lsfg` and `research/lsfg-vk-windows`.
See `UPSTREAM_PATCHES.md` for the exact upstream commit and four correctness fixes.

Build locally with `pc/native/lsfg/build.ps1`; deploy with
`tools/install-lsfg-playkit.ps1`. The installer backs up existing menu files
and any previous LSFG assets. It leaves the original MPV binary and existing
RIFE/preset entries intact. The Bridge streaming catalog does not expose the
desktop-only Lua actions yet: this delivery implements LSFG on desktop first.

Bounded validation: x1 bypass, x2/x3/x4 generated pixels/FPS/frame counts, source
frame identity, float16 output validity and discontinuity requests were checked
through the real GPU host and production VS adapter. Actual PlayKit MPV also
executed the Lua x3 selection and produced 18 processed frames from a 14-frame
256x192 ten-bit fixture. A subsequent 1920x1080 RGBH quality x2 latency sample on
the RTX 5080 measured 9.55 ms per warm source pair after the readback-memory fix,
compared with 712.23 ms before it; the 23.976 fps source-pair budget is 41.71 ms.
This is a short integration/throughput sample, not a full-episode or combined
upscaler benchmark.

For a bounded diagnostic capture, set `JUB_LSFG_DIAGNOSTICS=1` before starting
the process. `_Host.timings()` returns cumulative stage times in nanoseconds,
processed-pair/reset/warmup counters, and upload/readback Vulkan memory flags.
Normal playback does not log these values or run the timing clocks. Readback
must prefer CPU-cached coherent memory; uncached GPU/BAR mappings are unsuitable
for planar component reads. Where a device lacks a cached coherent memory type,
the host first copies the contiguous mapping to ordinary CPU memory.

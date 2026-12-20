# Mali / NSUNSR performance baseline

## Purpose

Collect evidence before changing FEX, Wine, DXVK, or graphics-driver defaults. The
20 FPS result on one runtime versus about 30 FPS on GameNative/Winlator is a
useful symptom, but it does not identify the bottleneck by itself.

This procedure is observational: it does not change runtime settings, disable
VSync, force a graphics backend, or modify the Android device.

## Test controls

For each runtime (Amphora, GameNative, and Winlator Mali), keep these constant:

- Same phone, game build, save/scene, resolution, graphics options, and display refresh rate.
- Start each run at a comparable battery level and thermal state; remove charging
  as a variable where practical.
- Use the same performance mode and background-app conditions.
- Run the same scene for at least 180 seconds after shaders have warmed up.
- Record the FPS overlay's average and 1% low if available. Also record whether
  the overlay reports frame time in milliseconds.
- Repeat each runtime three times. Note shader-cache state (cold/warm).

A 30 FPS target corresponds to roughly 33.3 ms per frame. Average FPS alone can
hide stutter, so compare 1% lows and frame-time consistency as well.

## Capture Android telemetry

1. Enable Android Developer Options and USB debugging, connect the phone to a
   computer with ADB installed.
2. Find the game/runtime PID while the game is running:
   `adb shell ps -A`
   Use the PID for the process doing the emulation/rendering, not automatically
   the launcher PID. If the game uses several processes, capture the main Wine
   game process and note any additional relevant PIDs.
3. From this repository, run:

   ```sh
   python3 dev/benchmark-android.py --pid PID --seconds 180 --interval 1 --out amphora-run-1
   ```

   Add `--serial DEVICE_SERIAL` if more than one ADB device is connected.
4. Repeat with separate output directories for GameNative and Winlator. The
   script saves `samples.csv`, device properties, thermal snapshots, process
   list, and logcat. It does not calculate FPS.

If ADB cannot read a frequency or thermal node, that field may be blank. This
is normal on production Android builds with restricted sysfs access.

## Interpretation guide

- **Thermal status rises / clocks fall during the run:** investigate thermal
  throttling and repeat from a comparable cool state.
- **One CPU core stays heavily loaded while GPU frequency is low:** investigate
  translation / emulation CPU overhead; do not blindly change FEX defaults.
- **GPU frequency/load is high and frame time is long:** investigate the Vulkan
  Wrapper / Mali driver path, shader compilation, and graphics workload.
- **Stutter mostly disappears after the first pass:** shader or pipeline cache
  warm-up may be a major contributor.
- **Amphora differs from GameNative/Winlator:** compare actual backend, driver,
  DXVK version, prefix DLL mapping, VSync/limiter, and FEX configuration before
  changing anything.

Frequency alone is not utilization, and Android process CPU accounting does
not identify which thread or subsystem is responsible. Use Perfetto or a
device-side profiler for deeper attribution when available.

## Important graphics note

Turnip is the Freedreno/Adreno Vulkan driver; it is not the Mali driver for the
Helio G100. The current runtime packages a Vulkan Wrapper for non-Adreno
devices and Mesa WGL/Zink. Their compatibility and performance on this exact
Mali device must be measured. Do not route Mali to Turnip or label the wrapper
as a native Mali driver.

## Report template

| Runtime | Backend / driver | Avg FPS | 1% low | Avg frame time | Thermal start/end | Shader cache |
|---|---|---:|---:|---:|---|---|
| Amphora | | | | | | |
| GameNative | | | | | | |
| Winlator Mali | | | | | | |

Attach each capture directory (or at least `samples.csv` and `logcat.txt`)
alongside the filled table. Only after this comparison should per-game FEX or
graphics settings be tuned.

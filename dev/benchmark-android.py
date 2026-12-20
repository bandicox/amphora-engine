#!/usr/bin/env python3
"""Collect non-invasive Android runtime telemetry over ADB during a game run.

This does not estimate FPS. It records process CPU/memory, CPU/GPU devfreq,
thermal snapshots, device properties, and optional logcat for later correlation.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import pathlib
import subprocess
import sys
import time


def adb(serial: str | None, *args: str, timeout: int = 8) -> str:
    cmd = ["adb"]
    if serial:
        cmd += ["-s", serial]
    cmd += list(args)
    try:
        result = subprocess.run(cmd, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=timeout)
        return result.stdout.strip()
    except (OSError, subprocess.TimeoutExpired) as exc:
        return f"ERROR: {exc}"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pid", required=True, help="Android PID of the game/runtime process")
    parser.add_argument("--seconds", type=int, default=180, help="capture duration (default: 180)")
    parser.add_argument("--interval", type=float, default=1.0, help="sampling interval in seconds")
    parser.add_argument("--serial", help="ADB device serial when multiple devices are connected")
    parser.add_argument("--out", default="android-game-benchmark", help="output directory")
    args = parser.parse_args()

    if not args.pid.isdigit() or args.seconds < 1 or args.interval <= 0:
        parser.error("PID must be numeric, seconds >= 1, and interval > 0")

    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    stamp = dt.datetime.now().astimezone().isoformat(timespec="seconds")
    (out / "capture-info.txt").write_text(
        f"Started: {stamp}\nPID: {args.pid}\nDuration: {args.seconds}s\n"
        f"Interval: {args.interval}s\nSerial: {args.serial or 'default'}\n"
    )

    device = adb(args.serial, "shell", "getprop")
    (out / "getprop.txt").write_text(device + "\n")
    thermal = adb(args.serial, "shell", "dumpsys", "thermalservice")
    (out / "thermal-start.txt").write_text(thermal + "\n")
    (out / "process-start.txt").write_text(
        adb(args.serial, "shell", "ps", "-A") + "\n"
    )

    log_cmd = ["adb"] + (["-s", args.serial] if args.serial else []) + [
        "logcat", "-v", "threadtime", "-T", "1"
    ]
    log_file = (out / "logcat.txt").open("w", encoding="utf-8")
    log_proc = None
    try:
        log_proc = subprocess.Popen(log_cmd, stdout=log_file,
                                    stderr=subprocess.STDOUT, text=True)
    except OSError as exc:
        log_file.write(f"Could not start logcat: {exc}\n")

    csv_path = out / "samples.csv"
    with csv_path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(["elapsed_s", "wall_time", "proc_stat", "proc_statm",
                         "cpu_freq_khz", "gpu_devfreq", "thermal_status"])
        start = time.monotonic()
        end = start + args.seconds
        while time.monotonic() < end:
            elapsed = time.monotonic() - start
            proc_stat = adb(args.serial, "shell", "cat", f"/proc/{args.pid}/stat")
            proc_statm = adb(args.serial, "shell", "cat", f"/proc/{args.pid}/statm")
            cpu_freq = adb(args.serial, "shell", "sh", "-c",
                "for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_cur_freq; "
                "do [ -r \"$f\" ] && echo \"$f=$(cat \"$f\")\"; done")
            gpu_freq = adb(args.serial, "shell", "sh", "-c",
                "for f in /sys/class/devfreq/*/cur_freq; "
                "do [ -r \"$f\" ] && echo \"$f=$(cat \"$f\")\"; done")
            thermal_status = ""
            if int(elapsed) % 5 == 0:
                thermal_status = adb(args.serial, "shell", "dumpsys", "thermalservice")
            writer.writerow([f"{elapsed:.1f}", dt.datetime.now().astimezone().isoformat(),
                             proc_stat, proc_statm, cpu_freq, gpu_freq, thermal_status])
            handle.flush()
            time.sleep(max(0, args.interval - (time.monotonic() - start - elapsed)))

    if log_proc and log_proc.poll() is None:
        log_proc.terminate()
        try:
            log_proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            log_proc.kill()
    log_file.close()
    (out / "thermal-end.txt").write_text(
        adb(args.serial, "shell", "dumpsys", "thermalservice") + "\n"
    )
    if "ERROR:" in device or "ERROR:" in proc_stat:
        print("Capture finished with ADB errors; inspect the output files.", file=sys.stderr)
        return 2
    print(f"Capture saved to: {out.resolve()}")
    print("Note: this telemetry does not measure FPS; pair it with the game's own FPS/frametime overlay.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

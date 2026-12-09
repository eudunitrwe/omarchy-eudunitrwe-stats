# omarchy-eudunitrwe-stats

An Omarchy shell bar widget that shows live system stats:

- **Bar:** CPU usage and temperature, memory usage, GPU usage and temperature (NVIDIA, via `nvidia-smi`), and network download/upload speed.
- **Card (left click):** CPU, CPU temperature, memory, swap, GPU usage, GPU memory, GPU temperature, download, upload, disk usage of `/`, load average and uptime.
- **Right click:** choose what the bar shows (CPU usage, CPU temperature, memory, GPU usage, GPU temperature, network speed), and check for updates.
- **Middle click:** opens `btop`.

## Settings

The choices are per-widget options in `~/.config/omarchy/shell.json`, all on by default. Besides the right-click card, they can be set from a terminal:

```bash
omarchy bar set eudunitrwe.omarchy-eudunitrwe-stats showNetwork false --json
```

Keys: `showCpu`, `showCpuTemp`, `showMemory`, `showGpu`, `showGpuTemp`, `showNetwork`.

The widget turns the urgent color when CPU or memory reaches 90%, the CPU reaches 90°C, the GPU reaches 95% or 85°C.

The stats are read locally from `/proc`, `/sys/class/hwmon`, `df` and `nvidia-smi`. The only network request is the update check (a `git fetch` from GitHub).

## Install

```bash
omarchy plugin add https://github.com/eudunitrwe/omarchy-eudunitrwe-stats --enable
```

The repository is private, so `git` must be able to authenticate to GitHub (for example with `gh auth setup-git`).

## Updates

The right-click card has an **Updates** section with the installed version. It checks GitHub by itself when the card opens (at most once an hour), or on **Check**. When there is something new, **Update now** runs `omarchy plugin update`, which fast-forwards this folder, validates the plugin and reloads it.

From a terminal:

```bash
omarchy plugin update eudunitrwe.omarchy-eudunitrwe-stats
```

# omarchy-eudunitrwe-stats

An Omarchy shell bar widget that shows live system stats:

- **Bar:** CPU usage and temperature, memory usage, GPU usage and temperature (NVIDIA, via `nvidia-smi`), and network download/upload speed.
- **Card (left click):** CPU, CPU temperature, memory, swap, GPU usage, GPU memory, GPU temperature, download, upload, disk usage of `/`, load average and uptime.
- **Right click:** choose what the bar shows (CPU usage, CPU temperature, memory, GPU usage, GPU temperature, network speed).
- **Middle click:** opens `btop`.

## Settings

The choices are per-widget options in `~/.config/omarchy/shell.json`, all on by default. Besides the right-click card, they can be set from a terminal:

```bash
omarchy bar set eudunitrwe.omarchy-eudunitrwe-stats showNetwork false --json
```

Keys: `showCpu`, `showCpuTemp`, `showMemory`, `showGpu`, `showGpuTemp`, `showNetwork`.

The widget turns the urgent color when CPU or memory reaches 90%, the CPU reaches 90°C, the GPU reaches 95% or 85°C.

Everything is read locally from `/proc`, `/sys/class/hwmon`, `df` and `nvidia-smi`; the plugin makes no network requests.

## Install

```bash
omarchy plugin add https://github.com/eudunitrwe/omarchy-eudunitrwe-stats --enable
```

The repository is private, so `git` must be able to authenticate to GitHub (for example with `gh auth setup-git`).

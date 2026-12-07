# omarchy-arch-stats

An Omarchy shell bar widget that shows live system stats:

- **Bar:** CPU usage and temperature, memory usage, GPU usage and temperature (NVIDIA, via `nvidia-smi`), and network download/upload speed.
- **Card (left click):** CPU, CPU temperature, memory, swap, GPU usage, GPU memory, GPU temperature, download, upload, disk usage of `/`, load average and uptime.
- **Middle click:** opens `btop`.

The widget turns the urgent color when CPU or memory reaches 90%, the CPU reaches 90°C, the GPU reaches 95% or 85°C.

Everything is read locally from `/proc`, `/sys/class/hwmon`, `df` and `nvidia-smi`; the plugin makes no network requests.

## Install

```bash
omarchy plugin add https://github.com/eudunitrwe/omarchy-arch-stats --enable
```

The repository is private, so `git` must be able to authenticate to GitHub (for example with `gh auth setup-git`).

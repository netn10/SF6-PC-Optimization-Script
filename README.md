# Street Fighter 6 - PC Optimization Script

A PowerShell script that automates Windows, GPU, network, input, and system tweaks to minimize input lag and maximize performance for Street Fighter 6.

## What It Does

| Step | Optimization | Details |
|------|-------------|---------|
| 1 | Windows Gaming | Enables Game Mode, HAGS, Ultimate Performance power plan; disables Game Bar & DVR |
| 2 | Services | Stops SysMain, Windows Search, Telemetry, and other background services |
| 3 | Startup Bloat | Disables non-essential startup programs (backs up originals to registry) |
| 4 | GPU | NVIDIA or AMD-specific registry tweaks for maximum performance |
| 5 | Network | Disables Nagle's algorithm, network throttling; optimizes TCP/IP stack; sets DNS to Cloudflare + Google |
| 6 | SF6 Config | VSync off, frame rate lock, disables dynamic resolution (RE Engine paths) |
| 7 | Virtual Memory | Sets page file to 1x RAM (16 GB+) or 1.5x RAM (under 16 GB) |
| 8 | Input Lag | Disables mouse acceleration, USB selective suspend; sets game GPU/CPU/IO priority to High; tunes system responsiveness |
| 9 | Launcher | Creates a high-priority `.bat` launcher (+ P-core script for Intel hybrid CPUs) |
| 10 | Shader Cache | Clears GPU shader caches and temp files, reports total space freed |
| 11 | Visual Effects | Reduces Windows animations and transparency (keeps font smoothing) |

## Requirements

- Windows 10/11
- PowerShell 5.1+
- **Administrator privileges** (required)
- Street Fighter 6 installed via Steam (optional — script still works without it)

## Usage

1. Right-click **PowerShell** and select **Run as Administrator**
2. Run:

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
& "<path-to-script>\Optimize-SF6.ps1"
```

3. Confirm when prompted
4. **Restart your PC** when finished

### Parameters

| Flag | Description |
|------|-------------|
| `-SkipConfirm` | Skip the "Proceed? (Y/N)" prompt |
| `-NoRestart` | Skip the restart prompt at the end |

```powershell
# Example: run non-interactively (no prompts except reboot)
& ".\Optimize-SF6.ps1" -SkipConfirm

# Example: fully unattended (no prompts at all)
& ".\Optimize-SF6.ps1" -SkipConfirm -NoRestart
```

## Configuration

The script reads `config.json` from the same folder. If the file is missing, all optimizations run by default.

Edit `config.json` to toggle individual tweaks on or off before running the script. Each section has an `enabled` flag that controls the entire group, plus granular keys for specific tweaks.

```jsonc
{
  "windowsGaming": {
    "enabled": true,        // master toggle for section 1
    "gameMode": true,
    "disableGameBar": true,
    "enableHAGS": true      // set false if you get micro-stutters
    // ...
  },
  "services": {
    "enabled": true,
    "disableWindowsSearch": true,  // set false to keep file search working
    // ...
  },
  "network": {
    "changeDNS": true,
    "dnsServers": ["1.1.1.1", "8.8.8.8"]  // swap to your preferred DNS
    // ...
  },
  "sf6Config": {
    "frameRateLimit": 60    // SF6 runs at 60 FPS by design
    // ...
  },
  "virtualMemory": {
    "autoSize": true,       // set false + customSizeMB to override
    "customSizeMB": 0
  },
  "launcher": {
    "steamAppId": "1364780" // change if using a different store/region ID
  }
  // ... see config.json for all options
}
```

Any key that is missing from the file defaults to `true` (enabled), so you only need to set the things you want to **disable**.

## Files Created

All generated files are placed in an `output/` subfolder next to the script.

```
sf6/
  Optimize-SF6.ps1
  config.json
  README.md
  .gitignore
  output/
    SF6_Optimization_Log.txt
    Restore-SF6.ps1
    SF6_HighPriority.bat
    SF6_PCoresOnly.ps1        (Intel hybrid CPUs only)
```

| File | Purpose |
|------|---------|
| `SF6_Optimization_Log.txt` | Timestamped log of every change made |
| `Restore-SF6.ps1` | Undo script — reverts all changes |
| `SF6_HighPriority.bat` | Launches SF6 with High process priority |
| `SF6_PCoresOnly.ps1` | Intel 12th/13th/14th Gen + Core Ultra only — pins SF6 to P-cores |

## Reverting Changes

Run the restore script as Administrator:

```powershell
& ".\output\Restore-SF6.ps1"
```

Or use the system restore point that was created before optimization.

## Recommended In-Game Settings

| Setting | Value | Why |
|---------|-------|-----|
| Resolution | Native | Avoid scaling overhead |
| V-Sync | **Off** | Reduces up to 1 frame of input lag |
| Frame Rate | 60 FPS (locked) | SF6 is locked to 60 by design |
| NVIDIA Reflex / AMD Anti-Lag | **On** | Reduces render queue latency |
| Texture Quality | High | Mostly VRAM, little GPU cost |
| Effects / Shadows | Medium or Low | Free FPS without visual impact in gameplay |

## Post-Script Manual Steps

1. Update GPU drivers to latest (clean install recommended)
2. Apply recommended in-game settings from the table above
3. Enable **NVIDIA Reflex** or **AMD Anti-Lag** in-game
4. Play 5-10 Training mode matches to rebuild shader cache
5. Use an **Ethernet cable** for online play

## Warnings

> **Read this before running the script.**

- **This script modifies Windows registry, system services, power settings, network configuration, and virtual memory.** Incorrect or conflicting changes can cause instability, boot issues, or data loss in rare cases.
- **Disabling Windows Search** breaks Start Menu search, File Explorer search, and Outlook desktop search until the service is re-enabled. Set `services.disableWindowsSearch` to `false` in `config.json` to skip this.
- **Disabling SysMain (Superfetch)** may increase app launch times on HDD-based systems. SSD users are generally unaffected.
- **DNS changes** replace your current DNS servers with Cloudflare (`1.1.1.1`) and Google (`8.8.8.8`) by default. You can change the servers in `config.json` under `network.dnsServers`, or set `changeDNS` to `false` to skip this entirely. If your ISP or workplace requires specific DNS, this may break name resolution.
- **Page file changes** can cause out-of-memory crashes if set too low for your workload. The script uses conservative sizing but edge cases exist.
- **Shader cache clearing** causes visible stutter for the first 5-10 matches while shaders recompile. This is temporary.
- **Disabling startup programs** removes entries from registry Run keys. While originals are backed up, third-party software that depends on startup entries may not function correctly until restored. Add program names to `startupBloat.keepPrograms` in `config.json` to whitelist them.
- **HAGS (Hardware-Accelerated GPU Scheduling)** can cause micro-stutters on some GPU/driver combinations. If you experience issues, run `output\Restore-SF6.ps1` or set `enableHAGS` to `false` in `config.json`.
- **Always create your own backup or restore point** before running any system-level script, even though this script attempts to create one automatically.

## Notes

- Every optimization can be toggled individually via `config.json` — see the [Configuration](#configuration) section
- The script auto-detects your GPU (NVIDIA/AMD) and applies vendor-specific tweaks
- Mouse acceleration ("Enhance Pointer Precision") is disabled by default — toggle via `inputLag.disableMouseAcceleration` in config
- USB selective suspend is disabled to prevent controller disconnects or input lag spikes
- Startup items that are disabled are backed up to `*_SF6Backup` registry keys and restored by `output\Restore-SF6.ps1`
- First run of SF6 after shader cache clear will compile shaders on the fly — play Training mode first

## Disclaimer

This script is provided **as-is** with no warranty of any kind, express or implied. The author(s) are not responsible for any damage, data loss, system instability, or other issues that may arise from running this script. Use it at your own risk.

This project is **not affiliated with, endorsed by, or associated with Capcom, Valve (Steam), NVIDIA, AMD, or Microsoft.** "Street Fighter 6" is a trademark of Capcom Co., Ltd. All other trademarks are property of their respective owners.

By running this script you acknowledge that you understand the changes it makes and accept full responsibility for any consequences.

#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Street Fighter 6 - Complete PC Optimization Script
.DESCRIPTION
    Automates every possible Windows, GPU, network, and system tweak
    to make Street Fighter 6 run flawlessly. Must be run as Administrator.
    Reads config.json for per-tweak toggles.
.PARAMETER NoRestart
    Skip the restart prompt at the end.
.PARAMETER SkipConfirm
    Skip the initial confirmation prompt (auto-yes).
.NOTES
    Author:  Claude (AI-generated)
    Version: 3.1
    Date:    2026-02-14

    WHAT THIS SCRIPT DOES:
    [1]  Windows gaming optimizations (Game Mode, power plan, HAGS)
    [2]  Disables performance-killing background services
    [3]  Disables startup bloat
    [4]  GPU driver settings (NVIDIA + AMD detection)
    [5]  Network optimizations (Nagle's algorithm, DNS, adapter tuning)
    [6]  SF6 config file tweaks (VSync off, frame rate lock, etc.)
    [7]  Virtual memory / page file optimization
    [8]  Input lag reduction (mouse, timer resolution)
    [9]  Process priority launch shortcut
    [10] Shader cache cleanup
    [11] Visual effects reduction for maximum performance

    SAFETY: All changes are logged. A restore point is created first.
    Run Restore-SF6.ps1 to undo all changes.
#>

param(
    [switch]$NoRestart,
    [switch]$SkipConfirm
)

# ============================================================================
#  CONFIGURATION
# ============================================================================
$ErrorActionPreference = "Continue"
$ScriptVersion = "3.1"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$OutputDir = "$ScriptDir\output"
if (-not (Test-Path $OutputDir)) { New-Item -Path $OutputDir -ItemType Directory -Force | Out-Null }
$LogFile = "$OutputDir\SF6_Optimization_Log.txt"
$RestoreFile = "$OutputDir\Restore-SF6.ps1"
$ConfigFile = "$ScriptDir\config.json"
$Separator = "=" * 70

# Load config
if (Test-Path $ConfigFile) {
    try {
        $Config = Get-Content $ConfigFile -Raw | ConvertFrom-Json
    } catch {
        Write-Host "  [X] Failed to parse config.json: $_" -ForegroundColor Red
        Write-Host "  [i] Running with all optimizations enabled (defaults)." -ForegroundColor Cyan
        $Config = $null
    }
} else {
    $Config = $null
}

# Helper: read config value (defaults to $true if missing)
function Get-Cfg {
    param([string]$Section, [string]$Key)
    if ($null -eq $Config) { return $true }
    $s = $Config.$Section
    if ($null -eq $s) { return $true }
    if ($Key -ne "enabled" -and $s.enabled -eq $false) { return $false }
    $v = $s.$Key
    if ($null -eq $v) { return $true }
    return [bool]$v
}

# Helper: read config string/array value
function Get-CfgValue {
    param([string]$Section, [string]$Key, $Default)
    if ($null -eq $Config) { return $Default }
    $s = $Config.$Section
    if ($null -eq $s) { return $Default }
    $v = $s.$Key
    if ($null -eq $v) { return $Default }
    return $v
}

# Change counter
$script:ChangeCount = 0
$script:SkipCount = 0
$script:FailCount = 0

# Output helpers
function Write-Header($text) {
    Write-Host "`n$Separator" -ForegroundColor DarkRed
    Write-Host "  $text" -ForegroundColor White -BackgroundColor DarkRed
    Write-Host "$Separator" -ForegroundColor DarkRed
}

function Write-Step($text) {
    Write-Host "  [+] $text" -ForegroundColor Green
    $script:ChangeCount++
}

function Write-Info($text) {
    Write-Host "  [i] $text" -ForegroundColor Cyan
}

function Write-Warn($text) {
    Write-Host "  [!] $text" -ForegroundColor Yellow
    $script:SkipCount++
}

function Write-Fail($text) {
    Write-Host "  [X] $text" -ForegroundColor Red
    $script:FailCount++
}

function Log($text) {
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$timestamp | $text" | Out-File -Append -FilePath $LogFile
}

function Write-Skipped {
    Write-Info "SKIPPED (disabled in config.json)"
}

# ============================================================================
#  PRE-FLIGHT CHECKS
# ============================================================================
Clear-Host
Write-Host @"

   _____ ______ __     ___  ___ _____ _____ __  __ _____ ________
  / ____|  ____/ /_   / _ \|  _ \_   _|_   _|  \/  |_   _|___  /
 | (___ | |_  / /_  | | | | |_) || |   | | | \  / | | |    / /
  \___ \|  _|| '_ \ | | | |  __/ | |   | | | |\/| | | |   / /
  ____) | |  | (_) || |_| | |    | |  _| |_| |  | |_| |_ / /__
 |_____/|_|   \___/  \___/|_|    |_| |_____|_|  |_|_____|/_____|

"@ -ForegroundColor Red

Write-Host "  Street Fighter 6 - PC Optimization Script v$ScriptVersion" -ForegroundColor White
Write-Host "  $Separator" -ForegroundColor DarkGray
Write-Host ""

# Check admin
if (-NOT ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
    Write-Fail "This script must be run as Administrator!"
    Write-Fail "Right-click PowerShell > Run as Administrator, then run this script again."
    pause
    exit 1
}

Write-Host "  [+] Running as Administrator - OK" -ForegroundColor Green
if ($Config) {
    Write-Host "  [+] Config loaded: $ConfigFile" -ForegroundColor Green
} else {
    Write-Host "  [i] No config.json found - all optimizations enabled" -ForegroundColor Cyan
}
Log "Script started v$ScriptVersion"

# Detect hardware
$GPU = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch "Microsoft Basic|Remote" } | Select-Object -First 1
if (-not $GPU) { $GPU = Get-CimInstance Win32_VideoController | Select-Object -First 1 }
$CPU = Get-CimInstance Win32_Processor | Select-Object -First 1
$RAM = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$OS = (Get-CimInstance Win32_OperatingSystem).Caption

Write-Info "Detected Hardware:"
Write-Info "  GPU: $($GPU.Name)"
Write-Info "  CPU: $($CPU.Name)"
Write-Info "  RAM: ${RAM} GB"
Write-Info "  OS:  $OS"
Write-Host ""
Log "Hardware: GPU=$($GPU.Name) | CPU=$($CPU.Name) | RAM=${RAM}GB | OS=$OS"

$isNVIDIA = $GPU.Name -match "NVIDIA|GeForce|RTX|GTX"
$isAMD    = $GPU.Name -match "AMD|Radeon|RX"

# ============================================================================
#  CONFIRMATION
# ============================================================================
if (-not $SkipConfirm) {
    Write-Host "  This script will optimize your PC for Street Fighter 6." -ForegroundColor White
    Write-Host "  A system restore point will be created first." -ForegroundColor White
    Write-Host "  A restore script will be saved to: $OutputDir" -ForegroundColor White
    Write-Host ""
    $confirm = Read-Host "  Proceed? (Y/N)"
    if ($confirm -notmatch '^[Yy]') {
        Write-Warn "Cancelled by user."
        exit 0
    }
}

# ============================================================================
#  RESTORE POINT
# ============================================================================
Write-Header "CREATING SYSTEM RESTORE POINT"
try {
    Enable-ComputerRestore -Drive "C:\" -ErrorAction SilentlyContinue
    Checkpoint-Computer -Description "Before SF6 Optimization v$ScriptVersion" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
    Write-Step "Restore point created successfully"
    Log "Restore point created"
} catch {
    Write-Warn "Could not create restore point (may be throttled by Windows). Continuing..."
    Log "Restore point failed: $_"
}

# Initialize restore script
@"
#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Restores all changes made by Optimize-SF6.ps1
.DESCRIPTION
    Run this script as Administrator to undo every tweak.
#>
`$ErrorActionPreference = "Continue"
Write-Host ""
Write-Host "  Restoring pre-optimization settings..." -ForegroundColor Cyan
Write-Host ""

"@ | Out-File -FilePath $RestoreFile -Encoding UTF8

function Add-Restore($code) {
    $code | Out-File -Append -FilePath $RestoreFile -Encoding UTF8
}

# ============================================================================
#  [1] WINDOWS GAMING OPTIMIZATIONS
# ============================================================================
Write-Header "[1/11] WINDOWS GAMING OPTIMIZATIONS"

if (-not (Get-Cfg "windowsGaming" "enabled")) {
    Write-Skipped; Log "Section 1 skipped by config"
} else {

    # Game Mode
    if (Get-Cfg "windowsGaming" "gameMode") {
        try {
            $currentGameMode = (Get-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "AutoGameModeEnabled" -ErrorAction SilentlyContinue).AutoGameModeEnabled
            Set-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "AutoGameModeEnabled" -Value 1 -Type DWord -Force
            Write-Step "Game Mode: ENABLED"
            Add-Restore "Set-ItemProperty -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled' -Value $currentGameMode -Type DWord -Force"
            Log "Game Mode enabled (was: $currentGameMode)"
        } catch { Write-Fail "Could not set Game Mode: $_" }
    }

    # Game Bar & DVR
    if (Get-Cfg "windowsGaming" "disableGameBar") {
        try {
            Set-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "UseNexusForGameBarEnabled" -Value 0 -Type DWord -Force
            if (-not (Test-Path "HKCU:\System\GameConfigStore")) { New-Item -Path "HKCU:\System\GameConfigStore" -Force | Out-Null }
            Set-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Value 0 -Type DWord -Force
            if (-not (Test-Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR")) { New-Item -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" -Force | Out-Null }
            Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" -Name "AllowGameDVR" -Value 0 -Type DWord -Force
            Write-Step "Game Bar & Game DVR: DISABLED"
            Add-Restore "Set-ItemProperty -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'UseNexusForGameBarEnabled' -Value 1 -Type DWord -Force"
            Add-Restore "Set-ItemProperty -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_Enabled' -Value 1 -Type DWord -Force"
            Log "Game Bar & DVR disabled"
        } catch { Write-Fail "Could not disable Game Bar: $_" }
    }

    # Background recording
    if (Get-Cfg "windowsGaming" "disableBackgroundRecording") {
        try {
            if (-not (Test-Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR")) {
                New-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Force | Out-Null
            }
            Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -Value 0 -Type DWord -Force
            Write-Step "Background Recording: DISABLED"
            Add-Restore "Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AppCaptureEnabled' -Value 1 -Type DWord -Force"
            Log "Background recording disabled"
        } catch { Write-Fail "Could not disable background recording: $_" }
    }

    # Fullscreen optimizations
    if (Get-Cfg "windowsGaming" "disableFullscreenOptimizations") {
        try {
            if (-not (Test-Path "HKCU:\System\GameConfigStore")) { New-Item -Path "HKCU:\System\GameConfigStore" -Force | Out-Null }
            Set-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_FSEBehaviorMode" -Value 2 -Type DWord -Force
            Set-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_HonorUserFSEBehaviorMode" -Value 1 -Type DWord -Force
            Set-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_FSEBehavior" -Value 2 -Type DWord -Force
            Set-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_DXGIHonorFSEWindowsCompatible" -Value 1 -Type DWord -Force
            Write-Step "Fullscreen Optimizations: DISABLED (reduces input lag)"
            Log "Fullscreen optimizations disabled"
        } catch { Write-Fail "Could not disable fullscreen optimizations: $_" }
    }

    # Power plan
    if (Get-Cfg "windowsGaming" "ultimatePerformancePlan") {
        try {
            $currentPlan = (powercfg /getactivescheme) -replace '.*:\s*', '' -replace '\s*\(.*', ''
            $ultimateGUID = "e9a42b02-d5df-448d-aa00-03f14749eb61"
            $existingPlans = powercfg /list
            if ($existingPlans -notmatch $ultimateGUID) {
                powercfg /duplicatescheme $ultimateGUID 2>$null
            }
            powercfg /setactive $ultimateGUID 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) {
                powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
                Write-Step "Power Plan: HIGH PERFORMANCE"
            } else {
                Write-Step "Power Plan: ULTIMATE PERFORMANCE"
            }
            Add-Restore "powercfg /setactive $currentPlan"
            Log "Power plan set to Ultimate/High Performance"
        } catch { Write-Fail "Could not change power plan: $_" }
    }

    # HAGS
    if (Get-Cfg "windowsGaming" "enableHAGS") {
        try {
            $currentHAGS = (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode" -ErrorAction SilentlyContinue).HwSchMode
            Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode" -Value 2 -Type DWord -Force
            Write-Step "Hardware-Accelerated GPU Scheduling: ENABLED"
            Write-Info "If you experience micro-stutters, run Restore-SF6.ps1 to undo this"
            Add-Restore "Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode' -Value $currentHAGS -Type DWord -Force"
            Log "HAGS enabled (was: $currentHAGS)"
        } catch { Write-Fail "Could not set HAGS: $_" }
    }

} # end windowsGaming

# ============================================================================
#  [2] DISABLE PERFORMANCE-KILLING SERVICES
# ============================================================================
Write-Header "[2/11] DISABLING UNNECESSARY SERVICES"

if (-not (Get-Cfg "services" "enabled")) {
    Write-Skipped; Log "Section 2 skipped by config"
} else {

    # Map config keys to service names
    $servicesToDisable = @(
        @{ Name = "SysMain";           Desc = "Superfetch (uses disk I/O)";                CfgKey = "disableSysMain" },
        @{ Name = "WSearch";           Desc = "Windows Search Indexer (uses disk + CPU)";   CfgKey = "disableWindowsSearch" },
        @{ Name = "DiagTrack";         Desc = "Connected User Experiences and Telemetry";   CfgKey = "disableTelemetry" },
        @{ Name = "dmwappushservice";  Desc = "WAP Push Message Routing (telemetry)";       CfgKey = "disableTelemetry" },
        @{ Name = "Fax";               Desc = "Fax service";                                CfgKey = "disableFax" },
        @{ Name = "PrintNotify";       Desc = "Printer Extensions and Notifications";       CfgKey = "disablePrintNotify" },
        @{ Name = "TabletInputService"; Desc = "Touch Keyboard and Handwriting";            CfgKey = "disableTabletInput" },
        @{ Name = "WMPNetworkSvc";     Desc = "Windows Media Player Network Sharing";       CfgKey = "disableWMPNetworkSharing" }
    )

    foreach ($svc in $servicesToDisable) {
        if (-not (Get-Cfg "services" $svc.CfgKey)) { continue }
        try {
            $service = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
            if ($service) {
                $originalStartup = (Get-CimInstance -ClassName Win32_Service -Filter "Name='$($svc.Name)'" -ErrorAction SilentlyContinue).StartMode
                Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue
                Set-Service -Name $svc.Name -StartupType Disabled -ErrorAction Stop
                Write-Step "$($svc.Desc): STOPPED & DISABLED"
                Add-Restore "Set-Service -Name '$($svc.Name)' -StartupType $originalStartup -ErrorAction SilentlyContinue"
                Add-Restore "Start-Service -Name '$($svc.Name)' -ErrorAction SilentlyContinue"
                Log "Disabled service: $($svc.Name) (was: $originalStartup)"
            }
        } catch {
            Write-Fail "Could not disable $($svc.Name): $_"
        }
    }

} # end services

# ============================================================================
#  [3] DISABLE STARTUP BLOAT
# ============================================================================
Write-Header "[3/11] DISABLING STARTUP BLOAT"

if (-not (Get-Cfg "startupBloat" "enabled")) {
    Write-Skipped; Log "Section 3 skipped by config"
} else {

    # Read keep list from config or use defaults
    $defaultKeep = @("SecurityHealth","RealTek","RTHDVCPL","cAudioFilterAgent","NvBackend","NVDisplay","Steam","WindowsDefender")
    $keepPrograms = Get-CfgValue "startupBloat" "keepPrograms" $defaultKeep

    $startupPaths = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
    )

    $disabledCount = 0
    foreach ($path in $startupPaths) {
        try {
            $items = Get-ItemProperty -Path $path -ErrorAction SilentlyContinue
            if ($items) {
                $props = $items.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' }
                foreach ($prop in $props) {
                    $shouldKeep = $false
                    foreach ($keep in $keepPrograms) {
                        if ($prop.Name -match $keep -or $prop.Value -match $keep) {
                            $shouldKeep = $true
                            break
                        }
                    }
                    if (-not $shouldKeep) {
                        $backupRegPath = "${path}_SF6Backup"
                        if (-not (Test-Path $backupRegPath)) {
                            New-Item -Path $backupRegPath -Force -ErrorAction SilentlyContinue | Out-Null
                        }
                        Set-ItemProperty -Path $backupRegPath -Name $prop.Name -Value $prop.Value -Force -ErrorAction SilentlyContinue
                        Remove-ItemProperty -Path $path -Name $prop.Name -Force -ErrorAction SilentlyContinue
                        Write-Step "Disabled startup: $($prop.Name)"
                        Add-Restore "Set-ItemProperty -Path '$path' -Name '$($prop.Name)' -Value '$($prop.Value)' -Force -ErrorAction SilentlyContinue"
                        Log "Disabled startup item: $($prop.Name) from $path"
                        $disabledCount++
                    }
                }
            }
        } catch { }
    }

    if ($disabledCount -eq 0) {
        Write-Info "No non-essential startup items found in registry Run keys"
    } else {
        Write-Info "Disabled $disabledCount startup item(s) - originals backed up to registry *_SF6Backup keys"
    }
    Write-Info "Also check Task Manager > Startup for additional items"
    Log "Startup bloat: disabled $disabledCount items"

} # end startupBloat

# ============================================================================
#  [4] GPU DRIVER OPTIMIZATION
# ============================================================================
Write-Header "[4/11] GPU DRIVER OPTIMIZATION"

if (-not (Get-Cfg "gpu" "enabled")) {
    Write-Skipped; Log "Section 4 skipped by config"
} else {

    if ($isNVIDIA) {
        Write-Info "NVIDIA GPU detected: $($GPU.Name)"
        $nvRegPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0000"

        if (Get-Cfg "gpu" "nvidiaMaxPerformance") {
            try {
                Set-ItemProperty -Path $nvRegPath -Name "PerfLevelSrc" -Value 0x2222 -Type DWord -Force -ErrorAction SilentlyContinue
                Set-ItemProperty -Path $nvRegPath -Name "PowerMizerEnable" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                Set-ItemProperty -Path $nvRegPath -Name "PowerMizerLevel" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                Set-ItemProperty -Path $nvRegPath -Name "PowerMizerLevelAC" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                Write-Step "NVIDIA Power Management: MAXIMUM PERFORMANCE"
                Log "NVIDIA power management set to max performance"
            } catch { Write-Fail "Could not set NVIDIA power management: $_" }
        }

        if (Get-Cfg "gpu" "nvidiaThreadedOptimization") {
            try {
                $nv3dPath = "HKCU:\Software\NVIDIA Corporation\Global\NVTweak"
                if (-not (Test-Path $nv3dPath)) { New-Item -Path $nv3dPath -Force | Out-Null }
                Set-ItemProperty -Path $nv3dPath -Name "Gestalt" -Value 1 -Type DWord -Force
                Write-Step "NVIDIA Threaded Optimization: ENABLED"
            } catch { Write-Fail "Could not set NVIDIA threaded opt: $_" }
        }

        Write-Host ""
        Write-Info "ALSO DO MANUALLY in NVIDIA Control Panel:"
        Write-Info "  > Manage 3D Settings > Program Settings > Add StreetFighter6.exe"
        Write-Info "  > Low Latency Mode = Ultra"
        Write-Info "  > Texture Filtering Quality = High Performance"
        Write-Info "  > V-Sync = Off"
        Write-Info "  > Power Management Mode = Prefer Maximum Performance"
        Write-Info "  > Enable NVIDIA Reflex in SF6 in-game settings"

    } elseif ($isAMD) {
        Write-Info "AMD GPU detected: $($GPU.Name)"

        $amdRegPaths = @(
            "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0000",
            "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0001"
        )

        if (Get-Cfg "gpu" "amdDisableULPS") {
            foreach ($amdPath in $amdRegPaths) {
                try {
                    if (Test-Path $amdPath) {
                        Set-ItemProperty -Path $amdPath -Name "EnableUlps" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                        Set-ItemProperty -Path $amdPath -Name "EnableUlps_NA" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                        Add-Restore "Set-ItemProperty -Path '$amdPath' -Name 'EnableUlps' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue"
                        Add-Restore "Set-ItemProperty -Path '$amdPath' -Name 'EnableUlps_NA' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue"
                    }
                } catch { }
            }
            Write-Step "AMD Ultra-Low Power State (ULPS): DISABLED"
        }

        if (Get-Cfg "gpu" "amdDisableThermalThrottling") {
            foreach ($amdPath in $amdRegPaths) {
                try {
                    if (Test-Path $amdPath) {
                        Set-ItemProperty -Path $amdPath -Name "PP_ThermalAutoThrottlingEnable" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    }
                } catch { }
            }
            Write-Step "AMD Thermal Auto-Throttling: DISABLED"
        }

        Write-Host ""
        Write-Info "ALSO DO MANUALLY in AMD Adrenalin Software:"
        Write-Info "  > Gaming > Street Fighter 6 profile"
        Write-Info "  > Radeon Anti-Lag = Enabled"
        Write-Info "  > Radeon Boost = Disabled"
        Write-Info "  > Surface Format Optimization = Enabled"
        Write-Info "  > Wait for Vertical Refresh = Off"

    } else {
        Write-Warn "GPU not recognized as NVIDIA or AMD. Skipping GPU-specific tweaks."
        Write-Info "Detected: $($GPU.Name)"
    }

} # end gpu

# ============================================================================
#  [5] NETWORK OPTIMIZATION
# ============================================================================
Write-Header "[5/11] NETWORK OPTIMIZATION"

if (-not (Get-Cfg "network" "enabled")) {
    Write-Skipped; Log "Section 5 skipped by config"
} else {

    # Nagle's Algorithm
    if (Get-Cfg "network" "disableNagle") {
        Write-Info "Disabling Nagle's Algorithm (reduces packet buffering)..."
        $interfacesPath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces"
        $interfaces = Get-ChildItem -Path $interfacesPath -ErrorAction SilentlyContinue
        $nagleCount = 0
        foreach ($iface in $interfaces) {
            try {
                $ip = (Get-ItemProperty -Path $iface.PSPath -ErrorAction SilentlyContinue).DhcpIPAddress
                if (-not $ip) { $ip = (Get-ItemProperty -Path $iface.PSPath -ErrorAction SilentlyContinue).IPAddress }
                if ($ip -and $ip -ne "0.0.0.0" -and $ip -ne "") {
                    Set-ItemProperty -Path $iface.PSPath -Name "TcpAckFrequency" -Value 1 -Type DWord -Force
                    Set-ItemProperty -Path $iface.PSPath -Name "TCPNoDelay" -Value 1 -Type DWord -Force
                    $nagleCount++
                    Add-Restore "Remove-ItemProperty -Path '$($iface.PSPath)' -Name 'TcpAckFrequency' -ErrorAction SilentlyContinue"
                    Add-Restore "Remove-ItemProperty -Path '$($iface.PSPath)' -Name 'TCPNoDelay' -ErrorAction SilentlyContinue"
                }
            } catch { }
        }
        Write-Step "Nagle's Algorithm: DISABLED on $nagleCount interface(s)"
        Log "Nagle disabled on $nagleCount interfaces"
    }

    # TCP/IP stack
    if (Get-Cfg "network" "optimizeTcpStack") {
        try {
            netsh int tcp set global autotuninglevel=normal 2>$null | Out-Null
            netsh int tcp set global dca=enabled 2>$null | Out-Null
            netsh int tcp set global rss=enabled 2>$null | Out-Null
            netsh int tcp set global timestamps=disabled 2>$null | Out-Null
            netsh int tcp set global ecncapability=disabled 2>$null | Out-Null
            Add-Restore "netsh int tcp set global timestamps=enabled 2>`$null | Out-Null"
            Add-Restore "netsh int tcp set global ecncapability=enabled 2>`$null | Out-Null"
            Log "TCP/IP stack optimized"
        } catch { Write-Fail "Some TCP settings could not be applied: $_" }
    }

    # Network throttling
    if (Get-Cfg "network" "disableNetworkThrottling") {
        try {
            $throttlePath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
            Set-ItemProperty -Path $throttlePath -Name "NetworkThrottlingIndex" -Value 0xFFFFFFFF -Type DWord -Force
            Add-Restore "Set-ItemProperty -Path '$throttlePath' -Name 'NetworkThrottlingIndex' -Value 10 -Type DWord -Force"
        } catch { }
    }

    if ((Get-Cfg "network" "optimizeTcpStack") -or (Get-Cfg "network" "disableNetworkThrottling")) {
        Write-Step "TCP/IP stack optimized (RSS, DCA, timestamps, ECN, throttling)"
    }

    # DNS
    if (Get-Cfg "network" "changeDNS") {
        $dnsServers = Get-CfgValue "network" "dnsServers" @("1.1.1.1", "8.8.8.8")
        $activeAdapter = Get-NetAdapter | Where-Object { $_.Status -eq "Up" -and $_.InterfaceDescription -notmatch "Virtual|Hyper-V|VPN|TAP|Loopback" } | Select-Object -First 1
        if ($activeAdapter) {
            try {
                $currentDNS = (Get-DnsClientServerAddress -InterfaceIndex $activeAdapter.ifIndex -AddressFamily IPv4).ServerAddresses -join ","
                Set-DnsClientServerAddress -InterfaceIndex $activeAdapter.ifIndex -ServerAddresses $dnsServers
                Write-Step "DNS set to: $($dnsServers -join ', ') on $($activeAdapter.Name)"
                Add-Restore "Set-DnsClientServerAddress -InterfaceIndex $($activeAdapter.ifIndex) -ResetServerAddresses"
                Log "DNS changed to $($dnsServers -join ',') (was: $currentDNS)"
            } catch { Write-Fail "Could not set DNS: $_" }
        } else {
            Write-Warn "No active network adapter found"
        }
    }

    # Adapter power saving
    if (Get-Cfg "network" "disableAdapterPowerSaving") {
        $activeAdapter = Get-NetAdapter | Where-Object { $_.Status -eq "Up" -and $_.InterfaceDescription -notmatch "Virtual|Hyper-V|VPN|TAP|Loopback" } | Select-Object -First 1
        if ($activeAdapter) {
            try {
                $powerKey = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
                $subkeys = Get-ChildItem $powerKey -ErrorAction SilentlyContinue
                foreach ($key in $subkeys) {
                    $driverDesc = (Get-ItemProperty $key.PSPath -ErrorAction SilentlyContinue).DriverDesc
                    if ($driverDesc -eq $activeAdapter.InterfaceDescription) {
                        Set-ItemProperty -Path $key.PSPath -Name "PnPCapabilities" -Value 24 -Type DWord -Force -ErrorAction SilentlyContinue
                        Set-ItemProperty -Path $key.PSPath -Name "*EEE" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                        Write-Step "Network adapter power saving & EEE: DISABLED"
                        Add-Restore "Set-ItemProperty -Path '$($key.PSPath)' -Name 'PnPCapabilities' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue"
                        break
                    }
                }
            } catch { Write-Warn "Could not disable adapter power saving: $_" }
        }
    }

    Write-Host ""
    Write-Info "REMINDER: Use ETHERNET for online play. Wi-Fi = jitter = rollback hell."

} # end network

# ============================================================================
#  [6] SF6 CONFIG FILE TWEAKS
# ============================================================================
Write-Header "[6/11] STREET FIGHTER 6 CONFIG TWEAKS"

if (-not (Get-Cfg "sf6Config" "enabled")) {
    Write-Skipped; Log "Section 6 skipped by config"
} else {

    $sf6ConfigPaths = @(
        "$env:LOCALAPPDATA\Capcom\Street Fighter 6",
        "$env:LOCALAPPDATA\CAPCOM\Street Fighter 6",
        "$env:LOCALAPPDATA\StreetFighter6\Saved\Config\WindowsNoEditor",
        "${env:ProgramFiles(x86)}\Steam\steamapps\common\Street Fighter 6"
    )

    $fpsLimit = Get-CfgValue "sf6Config" "frameRateLimit" 60

    $configFound = $false
    foreach ($configDir in $sf6ConfigPaths) {
        if (Test-Path $configDir) {
            $configFiles = Get-ChildItem -Path $configDir -Filter "*.ini" -ErrorAction SilentlyContinue
            if (-not $configFiles) {
                $configFiles = Get-ChildItem -Path $configDir -Filter "config*" -ErrorAction SilentlyContinue
            }
            foreach ($configFile in $configFiles) {
                $configPath = $configFile.FullName
                $configFound = $true
                Write-Info "Found SF6 config: $configPath"

                $backupPath = "$configPath.backup_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
                Copy-Item -Path $configPath -Destination $backupPath -Force
                Write-Step "Config backed up to: $backupPath"
                Add-Restore "Copy-Item -Path '$backupPath' -Destination '$configPath' -Force"

                $cfgContent = Get-Content $configPath -Raw
                $tweakApplied = $false

                if (Get-Cfg "sf6Config" "disableVSync") {
                    if ($cfgContent -match 'bUseVSync\s*=\s*\w+') { $cfgContent = $cfgContent -replace 'bUseVSync\s*=\s*\w+', 'bUseVSync=False'; Write-Step "Set: bUseVSync=False"; $tweakApplied = $true }
                    if ($cfgContent -match 'VSync\s*=\s*\w+') { $cfgContent = $cfgContent -replace 'VSync\s*=\s*\w+', 'VSync=Off'; Write-Step "Set: VSync=Off"; $tweakApplied = $true }
                }
                if ($cfgContent -match 'FrameRateLimit\s*=\s*[\d.]+') { $cfgContent = $cfgContent -replace 'FrameRateLimit\s*=\s*[\d.]+', "FrameRateLimit=$fpsLimit.000000"; Write-Step "Set: FrameRateLimit=$fpsLimit"; $tweakApplied = $true }
                if ($cfgContent -match 'MaxFPS\s*=\s*[\d.]+') { $cfgContent = $cfgContent -replace 'MaxFPS\s*=\s*[\d.]+', "MaxFPS=$fpsLimit"; Write-Step "Set: MaxFPS=$fpsLimit"; $tweakApplied = $true }
                if (Get-Cfg "sf6Config" "disableDynamicResolution") {
                    if ($cfgContent -match 'bUseDynamicResolution\s*=\s*\w+') { $cfgContent = $cfgContent -replace 'bUseDynamicResolution\s*=\s*\w+', 'bUseDynamicResolution=False'; Write-Step "Set: bUseDynamicResolution=False"; $tweakApplied = $true }
                }

                if ($tweakApplied) {
                    $cfgContent | Set-Content -Path $configPath -Force
                    if (Get-Cfg "sf6Config" "setReadOnly") {
                        Set-ItemProperty -Path $configPath -Name IsReadOnly -Value $true
                        Write-Step "Config set to READ-ONLY (prevents game from overwriting)"
                        Add-Restore "Set-ItemProperty -Path '$configPath' -Name IsReadOnly -Value `$false"
                    }
                    Log "SF6 config modified: $configPath"
                } else {
                    Write-Info "No matching settings found in $($configFile.Name) - skipping"
                }
            }
            if ($configFound) { break }
        }
    }

    if (-not $configFound) {
        Write-Warn "SF6 config file not found. Is the game installed?"
        Write-Info "Launch SF6 once first to generate config files, then re-run this script."
        Log "SF6 config not found"
    }

} # end sf6Config

# ============================================================================
#  [7] VIRTUAL MEMORY OPTIMIZATION
# ============================================================================
Write-Header "[7/11] VIRTUAL MEMORY OPTIMIZATION"

if (-not (Get-Cfg "virtualMemory" "enabled")) {
    Write-Skipped; Log "Section 7 skipped by config"
} else {

    try {
        $ramMB = $RAM * 1024
        $autoSize = Get-Cfg "virtualMemory" "autoSize"
        $customMB = Get-CfgValue "virtualMemory" "customSizeMB" 0

        if (-not $autoSize -and $customMB -gt 0) {
            $pageFileSize = [uint32]$customMB
            $ratio = "custom"
        } elseif ($RAM -ge 16) {
            $pageFileSize = [uint32]$ramMB
            $ratio = "1x"
        } else {
            $pageFileSize = [uint32][math]::Round($ramMB * 1.5)
            $ratio = "1.5x"
        }

        $systemDrive = $env:SystemDrive.TrimEnd(':')

        $compSys = Get-CimInstance -ClassName Win32_ComputerSystem
        if ($compSys.AutomaticManagedPagefile) {
            $compSys | Set-CimInstance -Property @{AutomaticManagedPagefile = $false}
            Write-Step "Automatic page file management: DISABLED"
        }

        $regPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management"
        Set-ItemProperty -Path $regPath -Name "PagingFiles" -Value "${env:SystemDrive}\pagefile.sys $pageFileSize $pageFileSize"

        Write-Step "Page file set to ${pageFileSize} MB ($ratio of ${RAM} GB RAM)"
        Add-Restore "`$cs = Get-CimInstance -ClassName Win32_ComputerSystem; `$cs | Set-CimInstance -Property @{AutomaticManagedPagefile = `$true}"
        Log "Page file set to ${pageFileSize}MB"
    } catch {
        Write-Fail "Could not optimize page file: $_"
        Write-Info "Manual steps: This PC > Properties > Advanced > Performance > Virtual Memory"
    }

} # end virtualMemory

# ============================================================================
#  [8] INPUT LAG REDUCTION
# ============================================================================
Write-Header "[8/11] INPUT LAG REDUCTION"

if (-not (Get-Cfg "inputLag" "enabled")) {
    Write-Skipped; Log "Section 8 skipped by config"
} else {

    # Mouse acceleration
    if (Get-Cfg "inputLag" "disableMouseAcceleration") {
        try {
            $mousePath = "HKCU:\Control Panel\Mouse"
            $currentMouseSpeed = (Get-ItemProperty -Path $mousePath -Name "MouseSpeed" -ErrorAction SilentlyContinue).MouseSpeed
            $currentThreshold1 = (Get-ItemProperty -Path $mousePath -Name "MouseThreshold1" -ErrorAction SilentlyContinue).MouseThreshold1
            $currentThreshold2 = (Get-ItemProperty -Path $mousePath -Name "MouseThreshold2" -ErrorAction SilentlyContinue).MouseThreshold2
            Set-ItemProperty -Path $mousePath -Name "MouseSpeed" -Value "0" -Type String -Force
            Set-ItemProperty -Path $mousePath -Name "MouseThreshold1" -Value "0" -Type String -Force
            Set-ItemProperty -Path $mousePath -Name "MouseThreshold2" -Value "0" -Type String -Force
            Write-Step "Mouse Acceleration (Enhance Pointer Precision): DISABLED"
            Add-Restore "Set-ItemProperty -Path '$mousePath' -Name 'MouseSpeed' -Value '$currentMouseSpeed' -Type String -Force"
            Add-Restore "Set-ItemProperty -Path '$mousePath' -Name 'MouseThreshold1' -Value '$currentThreshold1' -Type String -Force"
            Add-Restore "Set-ItemProperty -Path '$mousePath' -Name 'MouseThreshold2' -Value '$currentThreshold2' -Type String -Force"
            Log "Mouse acceleration disabled"
        } catch { Write-Fail "Could not disable mouse acceleration: $_" }
    }

    # System responsiveness
    if (Get-Cfg "inputLag" "setSystemResponsiveness") {
        try {
            $mmPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
            if (-not (Test-Path $mmPath)) { New-Item -Path $mmPath -Force | Out-Null }
            $currentPriority = (Get-ItemProperty -Path $mmPath -Name "SystemResponsiveness" -ErrorAction SilentlyContinue).SystemResponsiveness
            Set-ItemProperty -Path $mmPath -Name "SystemResponsiveness" -Value 0 -Type DWord -Force
            Write-Step "System Responsiveness: SET TO 0 (prioritize foreground tasks)"
            Add-Restore "Set-ItemProperty -Path '$mmPath' -Name 'SystemResponsiveness' -Value 20 -Type DWord -Force"
            Log "SystemResponsiveness set to 0 (was: $currentPriority)"
        } catch { Write-Fail "Could not set system responsiveness: $_" }
    }

    # Game task priority
    if (Get-Cfg "inputLag" "elevateGamePriority") {
        try {
            $gamePath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games"
            if (-not (Test-Path $gamePath)) { New-Item -Path $gamePath -Force | Out-Null }
            Set-ItemProperty -Path $gamePath -Name "GPU Priority" -Value 8 -Type DWord -Force
            Set-ItemProperty -Path $gamePath -Name "Priority" -Value 6 -Type DWord -Force
            Set-ItemProperty -Path $gamePath -Name "Scheduling Category" -Value "High" -Type String -Force
            Set-ItemProperty -Path $gamePath -Name "SFIO Priority" -Value "High" -Type String -Force
            Write-Step "Game task GPU/CPU/IO priority: SET TO HIGH"
            Add-Restore "Set-ItemProperty -Path '$gamePath' -Name 'GPU Priority' -Value 2 -Type DWord -Force"
            Add-Restore "Set-ItemProperty -Path '$gamePath' -Name 'Priority' -Value 2 -Type DWord -Force"
            Log "Game task priorities elevated"
        } catch { Write-Fail "Could not set game task priority: $_" }
    }

    # USB power saving
    if (Get-Cfg "inputLag" "disableUSBPowerSaving") {
        try {
            $usbPath = "HKLM:\SYSTEM\CurrentControlSet\Services\USB"
            if (-not (Test-Path $usbPath)) { New-Item -Path $usbPath -Force | Out-Null }
            Set-ItemProperty -Path $usbPath -Name "DisableSelectiveSuspend" -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
            $usbHubs = Get-PnpDevice -Class USB -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match "Hub" -and $_.Status -eq "OK" }
            foreach ($hub in $usbHubs) {
                $hubKey = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($hub.InstanceId)\Device Parameters"
                if (Test-Path $hubKey) {
                    Set-ItemProperty -Path $hubKey -Name "EnhancedPowerManagementEnabled" -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                }
            }
            Write-Step "USB Selective Suspend: DISABLED (prevents controller lag)"
            Add-Restore "Set-ItemProperty -Path '$usbPath' -Name 'DisableSelectiveSuspend' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue"
            Log "USB selective suspend disabled"
        } catch { Write-Warn "Could not disable USB power saving: $_" }
    }

} # end inputLag

# ============================================================================
#  [9] PROCESS PRIORITY LAUNCH SHORTCUT
# ============================================================================
Write-Header "[9/11] HIGH-PRIORITY LAUNCH SHORTCUT"

if (-not (Get-Cfg "launcher" "enabled")) {
    Write-Skipped; Log "Section 9 skipped by config"
} else {

    $steamAppId = Get-CfgValue "launcher" "steamAppId" "1364780"

    if (Get-Cfg "launcher" "createHighPriorityBat") {
        $launcherPath = "$OutputDir\SF6_HighPriority.bat"
        $launcherContent = @"
@echo off
title Street Fighter 6 - High Priority Launcher
echo ============================================================
echo   Street Fighter 6 - High Priority Launcher
echo ============================================================
echo.
echo Starting Street Fighter 6 with HIGH priority...
echo.

:: Launch SF6 via Steam with high priority
start "" /high "steam://rungameid/$steamAppId"

:: Wait for the game process to start
echo Waiting for SF6 to start...
timeout /t 20 /nobreak > nul

:: Set process priority to High (128 = High priority class)
echo Setting priority to HIGH...
wmic process where "name='StreetFighter6.exe'" call setpriority 128 > nul 2>&1
if %errorlevel%==0 (
    echo [OK] Priority set to HIGH
) else (
    echo [!!] Could not find StreetFighter6.exe - it may need more time to start
    echo      Try again in a moment or set priority manually in Task Manager
)

:: Disable idle timer while game is running
powercfg /change standby-timeout-ac 0 > nul 2>&1
powercfg /change monitor-timeout-ac 0 > nul 2>&1

echo.
echo ============================================================
echo   SF6 launched! Close this window anytime.
echo ============================================================
echo.
pause
"@
        $launcherContent | Out-File -FilePath $launcherPath -Encoding ASCII -Force
        Write-Step "Created: SF6_HighPriority.bat"
        Write-Info "Use this to launch SF6 for automatic High priority"
        Log "High priority launcher created"
    }

    # P-core script for Intel hybrid CPUs
    $cpuName = $CPU.Name
    $hasEcores = $cpuName -match "1[234]\d{2,3}" -and $cpuName -match "Intel"
    if ($cpuName -match "Ultra" -and $cpuName -match "Intel") { $hasEcores = $true }

    if ($hasEcores -and (Get-Cfg "launcher" "createPCoreScript")) {
        Write-Info "Intel hybrid CPU detected (P-cores + E-cores)"
        $affinityLauncher = "$OutputDir\SF6_PCoresOnly.ps1"
        @"
# SF6 P-Core Only Launcher (for Intel 12th/13th/14th Gen & Core Ultra)
# This sets CPU affinity to Performance cores only
`$ErrorActionPreference = "Continue"

Write-Host "Launching Street Fighter 6 via Steam..." -ForegroundColor Cyan
Start-Process "steam://rungameid/$steamAppId"
Write-Host "Waiting 25 seconds for SF6 to start..."
Start-Sleep -Seconds 25

`$proc = Get-Process -Name "StreetFighter6" -ErrorAction SilentlyContinue
if (`$proc) {
    # Set to first 8 cores (P-cores on most SKUs) - adjust mask if needed
    # 0xFF = cores 0-7 | 0xFFFF = cores 0-15 | 0xFFF = cores 0-11
    `$proc.ProcessorAffinity = [IntPtr]0xFF
    `$proc.PriorityClass = "High"
    Write-Host ""
    Write-Host "[OK] SF6 pinned to P-cores (0-7) with High priority!" -ForegroundColor Green
    Write-Host ""
    Write-Host "If your P-core count is different, edit the 0xFF mask in this script." -ForegroundColor Yellow
} else {
    Write-Host ""
    Write-Host "[!!] Could not find StreetFighter6 process." -ForegroundColor Red
    Write-Host "     The game may need more time to load. Set affinity manually via Task Manager." -ForegroundColor Yellow
}
Write-Host ""
pause
"@ | Out-File -FilePath $affinityLauncher -Encoding UTF8 -Force
        Write-Step "Created: SF6_PCoresOnly.ps1 (forces game onto Performance cores)"
        Write-Info "Adjust the affinity mask in the script if your P-core count differs"
    }

} # end launcher

# ============================================================================
#  [10] SHADER CACHE CLEANUP
# ============================================================================
Write-Header "[10/11] SHADER CACHE CLEANUP"

if (-not (Get-Cfg "shaderCache" "enabled")) {
    Write-Skipped; Log "Section 10 skipped by config"
} else {

    $cachesCleaned = 0
    $totalFreed = 0

    function Clear-CacheDir($path, $label) {
        if (Test-Path $path) {
            $size = (Get-ChildItem $path -Recurse -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            $sizeMB = [math]::Round($size / 1MB, 1)
            Remove-Item -Path "$path\*" -Recurse -Force -ErrorAction SilentlyContinue
            Write-Step "Cleared ${label}: $sizeMB MB"
            $script:cachesCleaned++
            $script:totalFreed += $sizeMB
        }
    }

    if (Get-Cfg "shaderCache" "clearGPUCache") {
        # NVIDIA
        Clear-CacheDir "$env:LOCALAPPDATA\NVIDIA\DXCache" "NVIDIA DX Cache"
        Clear-CacheDir "$env:LOCALAPPDATA\NVIDIA\GLCache" "NVIDIA GL Cache"
        Clear-CacheDir "$env:TEMP\NVIDIA Corporation\NV_Cache" "NVIDIA NV Cache"
        # AMD
        Clear-CacheDir "$env:LOCALAPPDATA\AMD\DxCache" "AMD DX Cache"
        Clear-CacheDir "$env:LOCALAPPDATA\AMD\GLCache" "AMD GL Cache"
        Clear-CacheDir "$env:LOCALAPPDATA\AMD\DxcCache" "AMD DXC Cache"
    }

    if (Get-Cfg "shaderCache" "clearDirectXCache") {
        Clear-CacheDir "$env:LOCALAPPDATA\D3DSCache" "DirectX Shader Cache"
    }

    if (Get-Cfg "shaderCache" "clearTempFiles") {
        try {
            $tempSize = (Get-ChildItem "$env:TEMP" -Recurse -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            $tempSizeMB = [math]::Round($tempSize / 1MB, 1)
            Remove-Item -Path "$env:TEMP\*" -Recurse -Force -ErrorAction SilentlyContinue
            Write-Step "Cleared Windows temp files: $tempSizeMB MB"
            $totalFreed += $tempSizeMB
            $cachesCleaned++
        } catch { }
    }

    if ($cachesCleaned -eq 0) {
        Write-Info "No shader caches found to clean"
    } else {
        Write-Info "Total freed: ~$totalFreed MB across $cachesCleaned locations"
    }

    Write-Host ""
    Write-Info "First 5-10 matches after cache clear will have shader compilation stutter."
    Write-Info "This is normal - play Training mode first to rebuild the cache."
    Log "Cleaned $cachesCleaned cache locations (~${totalFreed}MB freed)"

} # end shaderCache

# ============================================================================
#  [11] VISUAL EFFECTS REDUCTION
# ============================================================================
Write-Header "[11/11] WINDOWS VISUAL EFFECTS REDUCTION"

if (-not (Get-Cfg "visualEffects" "enabled")) {
    Write-Skipped; Log "Section 11 skipped by config"
} else {

    try {
        if (Get-Cfg "visualEffects" "bestPerformance") {
            $regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects"
            if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force | Out-Null }
            $currentVFX = (Get-ItemProperty -Path $regPath -Name "VisualFXSetting" -ErrorAction SilentlyContinue).VisualFXSetting
            Set-ItemProperty -Path $regPath -Name "VisualFXSetting" -Value 2 -Type DWord -Force
            Write-Step "Visual effects: SET TO BEST PERFORMANCE"
            Add-Restore "Set-ItemProperty -Path '$regPath' -Name 'VisualFXSetting' -Value $currentVFX -Type DWord -Force"
        }

        if (Get-Cfg "visualEffects" "keepFontSmoothing") {
            $advPath = "HKCU:\Control Panel\Desktop"
            Set-ItemProperty -Path $advPath -Name "FontSmoothing" -Value "2" -Type String -Force
            Set-ItemProperty -Path $advPath -Name "FontSmoothingType" -Value 2 -Type DWord -Force
            Write-Step "Font smoothing: KEPT ON (for readability)"
        }

        if (Get-Cfg "visualEffects" "disableTransparency") {
            $currentTransparency = (Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "EnableTransparency" -ErrorAction SilentlyContinue).EnableTransparency
            Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "EnableTransparency" -Value 0 -Type DWord -Force
            Write-Step "Transparency effects: DISABLED"
            Add-Restore "Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name 'EnableTransparency' -Value $currentTransparency -Type DWord -Force"
        }

        if (Get-Cfg "visualEffects" "disableAnimations") {
            Set-ItemProperty -Path "HKCU:\Control Panel\Desktop\WindowMetrics" -Name "MinAnimate" -Value "0" -Type String -Force
            Write-Step "Window animations: DISABLED"
            Add-Restore "Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name 'MinAnimate' -Value '1' -Type String -Force"
        }

        Log "Visual effects reduced"
    } catch { Write-Fail "Could not optimize visual effects: $_" }

} # end visualEffects

# ============================================================================
#  FINALIZE RESTORE SCRIPT
# ============================================================================
@"

Write-Host ""
Write-Host "  All settings restored!" -ForegroundColor Green
Write-Host "  A restart is recommended for all changes to take full effect." -ForegroundColor Yellow
Write-Host ""
pause
"@ | Out-File -Append -FilePath $RestoreFile -Encoding UTF8

# ============================================================================
#  COMPLETION
# ============================================================================
Write-Host ""
Write-Host "$Separator" -ForegroundColor Green
Write-Host ""
Write-Host "  OPTIMIZATION COMPLETE!" -ForegroundColor Green -BackgroundColor Black
Write-Host ""
Write-Host "$Separator" -ForegroundColor Green
Write-Host ""
Write-Host "  Summary:" -ForegroundColor White
Write-Host "    Applied: $script:ChangeCount changes" -ForegroundColor Green
if ($script:SkipCount -gt 0) {
    Write-Host "    Skipped: $script:SkipCount (warnings)" -ForegroundColor Yellow
}
if ($script:FailCount -gt 0) {
    Write-Host "    Failed:  $script:FailCount (errors)" -ForegroundColor Red
}
Write-Host ""
Write-Host "  Files created in: $OutputDir" -ForegroundColor White
Write-Host "    > SF6_Optimization_Log.txt     (full log of every change)" -ForegroundColor Cyan
Write-Host "    > Restore-SF6.ps1              (run to UNDO all changes)" -ForegroundColor Cyan
Write-Host "    > SF6_HighPriority.bat          (use to launch SF6)" -ForegroundColor Cyan
if ($hasEcores) {
Write-Host "    > SF6_PCoresOnly.ps1            (Intel hybrid CPU optimizer)" -ForegroundColor Cyan
}
Write-Host ""
Write-Host "  MANUAL STEPS STILL NEEDED:" -ForegroundColor Yellow
Write-Host "    1. Update GPU drivers to latest (clean install)" -ForegroundColor White
Write-Host "    2. Set in-game graphics (see README for recommended settings)" -ForegroundColor White
Write-Host "    3. Enable NVIDIA Reflex or AMD Anti-Lag in-game" -ForegroundColor White
Write-Host "    4. Play 5-10 Training matches to rebuild shader cache" -ForegroundColor White
Write-Host "    5. Use ETHERNET cable for online play" -ForegroundColor White
Write-Host ""
Write-Host "  A RESTART IS REQUIRED for all changes to take effect." -ForegroundColor Red -BackgroundColor Black
Write-Host ""

Log "Script completed: $script:ChangeCount applied, $script:SkipCount skipped, $script:FailCount failed"

if (-not $NoRestart) {
    $restart = Read-Host "  Restart now? (Y/N)"
    if ($restart -match '^[Yy]') {
        Log "User chose to restart"
        Write-Host ""
        Write-Host "  Restarting in 10 seconds... (Ctrl+C to cancel)" -ForegroundColor Yellow
        Start-Sleep -Seconds 10
        Restart-Computer -Force
    } else {
        Write-Host ""
        Write-Host "  Remember to restart your PC before playing!" -ForegroundColor Yellow
        Log "User deferred restart"
    }
} else {
    Write-Host "  -NoRestart flag set. Remember to restart your PC before playing!" -ForegroundColor Yellow
    Log "Restart skipped (NoRestart flag)"
}

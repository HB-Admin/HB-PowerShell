<#
.SYNOPSIS
    HB-Admin Server Maintenance Script

.DESCRIPTION
    Performs disk cleanup, temp cleanup, Windows Update cache cleanup,
    and provides logging. Designed to be safe for production servers.

.NOTES
    Author : HB-Admin
    Version: 1.0
#>

[CmdletBinding()]
param(
    [switch]$ClearEventLogs,
    [switch]$RebootWhenDone
)

$BasePath   = "C:\ProgramData\HB-Automation"
$LogPath    = Join-Path $BasePath "Logs"
$LogFile    = Join-Path $LogPath ("Maintenance-" + (Get-Date -Format "yyyy-MM-dd_HH-mm") + ".log")


# Ensure log folder exists
if (!(Test-Path $LogPath)) {
    New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
}

function Write-Log {
    param([string]$Message)
    $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $line = "$timestamp - $Message"
    Add-Content -Path $LogFile -Value $line
    Write-Host $line
}

Write-Log "===== HB Server Maintenance Script Started ====="


# Disk Utilization
Write-Log "Checking disk usage..."

$drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used -gt 0 }
foreach ($d in $drives) {
    $pct = [math]::Round(($d.Used / ($d.Used + $d.Free)) * 100, 2)
    Write-Log ("Drive {0}: Used {1} GB / {2} GB ({3}%)" -f $d.Name, `
        [math]::Round($d.Used/1GB,2), `
        [math]::Round(($d.Used+$d.Free)/1GB,2), $pct)
}


# Temp Cleanup
Write-Log "Cleaning Windows temp directories..."

$tempPaths = @(
    "$env:TEMP",
    "C:\Windows\Temp",
    "C:\Windows\Prefetch",
    "C:\ProgramData\Microsoft\Windows\WER\ReportQueue"
)

foreach ($path in $tempPaths) {
    if (Test-Path $path) {
        try {
            Write-Log "Cleaning $path..."
            Get-ChildItem -Path $path -Recurse -Force -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }
        catch {
            Write-Log "Failed to clean $path : $_"
        }
    }
}


# Windows Update Cache Cleanup
Write-Log "Cleaning Windows Update cache..."

try {
    Stop-Service wuauserv -Force -ErrorAction SilentlyContinue
    Stop-Service bits -Force -ErrorAction SilentlyContinue

    Remove-Item "C:\Windows\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue

    Start-Service bits -ErrorAction SilentlyContinue
    Start-Service wuauserv -ErrorAction SilentlyContinue
}
catch {
    Write-Log "Windows Update cleanup failed: $_"
}


# Optional: Clear Event Logs
if ($ClearEventLogs) {
    Write-Log "Clearing Windows Event Logs..."

    wevtutil el | ForEach-Object {
        try {
            wevtutil cl $_
            Write-Log "Cleared event log: $_"
        }
        catch {
            Write-Log "Failed to clear event log $_"
        }
    }
} else {
    Write-Log "Event log clearing skipped."
}


# Reboot (Optional)
if ($RebootWhenDone) {
    Write-Log "Reboot requested. System will restart in 1 minute."
    Shutdown.exe /r /t 60 /c "HB-Automation scheduled maintenance reboot"
}

Write-Log "===== Maintenance Script Complete ====="

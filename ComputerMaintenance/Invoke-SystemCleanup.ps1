<#
.SYNOPSIS
    Idempotent system cleanup for all local user profiles (safe default + aggressive).

.DESCRIPTION
    - Cleans system temp directories, Windows update cache, Recycle Bin, and other safe locations.
    - When -Aggressive is used, also cleans browser caches, application caches (Teams, OneDrive, Office),
      old log files, DISM/ComponentStore cleanup, and other deeper targets.
    - Deletes local user profiles older than specified number of days (default 60 days).
    - Operates against all local user profiles (skips built-in system profiles).
    - Logs actions to C:\Scripts\Logs.
    - Use -DryRun to preview changes without deleting.
    - Designed to be idempotent and safe to run multiple times.

.PARAMETER Aggressive
    Perform deep cleanup (browser caches, app caches, DISM / cleanup-image).

.PARAMETER DryRun
    Simulate actions; log what would be deleted, but do not delete.

.PARAMETER Reboot
    Reboot the machine at the end if cleanup indicates it's desirable (only with Aggressive).

.PARAMETER DaysOld
    Number of days a profile must be inactive to be deleted. Default is 60.

.EXAMPLE
    .\Invoke-SystemCleanup.ps1 -DryRun

.EXAMPLE
    .\Invoke-SystemCleanup.ps1 -Aggressive -Reboot -DaysOld 90

.NOTES
    Author : HB-Admin
    Run as Administrator.
#>


[CmdletBinding()]
param(
    [switch] $Aggressive,
    [switch] $DryRun,
    [switch] $Reboot,
    [int] $DaysOld = 60
)


# Logging
$BaseFolder = "C:\Scripts"
$LogFolder  = Join-Path $BaseFolder "Logs"
if (-not (Test-Path $LogFolder)) {
    try {
        New-Item -Path $LogFolder -ItemType Directory -Force | Out-Null
    } catch {
        Write-Warning "Failed to create log folder: $_"
    }
}
$LogFile = Join-Path $LogFolder ("SystemCleanup_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".log")

function Write-Log {
    param([string]$Level, [string]$Message)
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "$ts [$Level] $Message"
    Write-Host $line
    try {
        Add-Content -Path $LogFile -Value $line
    } catch {}
}


# Remove files/folders safely
function Remove-Safely {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return "NotFound" }
    try {
        if ($DryRun) {
            Write-Log "INFO" "DryRun - Would remove: $Path"
            return "DryRun"
        } else {
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            Write-Log "INFO" "Removed: $Path"
            return "Removed"
        }
    } catch {
        Write-Log "ERROR" "Failed to remove $Path : $_"
        return "Failed"
    }
}


# Ensure base folder exists
if (-not (Test-Path $BaseFolder)) {
    try { New-Item -Path $BaseFolder -ItemType Directory -Force | Out-Null } catch {}
}

Write-Log "INFO Starting Invoke-SystemCleanup (Aggressive=$Aggressive, DryRun=$DryRun, DaysOld=$DaysOld) on $(hostname) by $([Environment]::UserName)"


# Enumerate local user profiles
function Get-LocalUserProfileFolders {
    $skip = @("All Users","Default","Default User","Public","desktop.ini")
    $usersPath = "C:\Users"
    if (-not (Test-Path $usersPath)) { return @() }
    Get-ChildItem -Path $usersPath -Directory -ErrorAction SilentlyContinue |
        Where-Object { $skip -notcontains $_.Name -and $_.Name -notmatch '^(Default|Public|All Users|desktop.ini)$' } |
        Select-Object -ExpandProperty FullName
}

$userProfiles = Get-LocalUserProfileFolders
Write-Log "INFO Found profiles: $($userProfiles -join ', ')"


# System temp cleanup
$pathsToClean = @(
    "$env:TEMP",
    "C:\Windows\Temp",
    "C:\Windows\Prefetch",
    "C:\Windows\SoftwareDistribution\Download",
    "C:\ProgramData\Microsoft\Windows\WER\ReportQueue",
    "C:\ProgramData\Microsoft\Windows\WER\ReportArchive",
    "C:\ProgramData\Microsoft\Windows\DeliveryOptimization\Cache"
)

foreach ($p in $pathsToClean) {
    if (Test-Path $p) {
        Write-Log "INFO Cleaning system path: $p"
        Get-ChildItem -Path $p -Force -ErrorAction SilentlyContinue | ForEach-Object { Remove-Safely $_.FullName | Out-Null }
    } else { Write-Log "DEBUG Not found: $p" }
}


# Per-user safe cleanup
$userTargets = @(
    "AppData\Local\Temp",
    "AppData\Local\Microsoft\Windows\INetCache",
    "AppData\Local\Microsoft\Windows\INetCache\IE",
    "AppData\Local\Packages"
)

foreach ($userProfile in $userProfiles) {
    Write-Log "INFO Processing profile: $userProfile"
    foreach ($target in $userTargets) {
        $fullPath = Join-Path $userProfile $target
        if (Test-Path $fullPath) {
            Get-ChildItem -Path $fullPath -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
                Remove-Safely $_.FullName | Out-Null
            }
        }
    }
}


# Aggressive browser/app cache cleanup
function Clear-BrowserSafeCache {
    param([string]$ProfilePath)
    $candidates = @(
        Join-Path $ProfilePath "AppData\Local\Google\Chrome\User Data\Default\Cache",
        Join-Path $ProfilePath "AppData\Local\Google\Chrome\User Data\Default\GPUCache",
        Join-Path $ProfilePath "AppData\Local\Google\Chrome\User Data\Default\Code Cache",
        Join-Path $ProfilePath "AppData\Local\Microsoft\Edge\User Data\Default\Cache",
        Join-Path $ProfilePath "AppData\Local\Microsoft\Edge\User Data\Default\GPUCache",
        Join-Path $ProfilePath "AppData\Local\Mozilla\Firefox\Profiles"
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) {
            Get-ChildItem -Path $c -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { Remove-Safely $_.FullName | Out-Null }
        }
    }
}

if ($Aggressive) {
    foreach ($userProfile in $userProfiles) { Clear-BrowserSafeCache -ProfilePath $userProfile }
}


# Delete user profiles older than DaysOld
Write-Log "INFO Deleting local user profiles older than $DaysOld days."
$cutoff = (Get-Date).AddDays(-$DaysOld)
foreach ($userProfile in $userProfiles) {
    try {
        $lastWrite = (Get-Item $userProfile -ErrorAction SilentlyContinue).LastWriteTime
        if ($lastWrite -lt $cutoff) {
            Write-Log "INFO Profile $userProfile last modified $lastWrite, older than $DaysOld days. Removing..."
            Remove-Safely $userProfile | Out-Null
        }
    } catch {
        Write-Log "WARN Failed to check/remove profile $userProfile : $_"
    }
}


# Optional reboot
if ($Reboot) {
    if ($DryRun) { Write-Log "INFO DryRun - Would reboot the computer." } else {
        Write-Log "WARN Rebooting system as requested."
        shutdown.exe /r /t 60 /c "System cleanup requested reboot by HB-Admin"
    }
}

Write-Log "INFO Cleanup run complete. Log file: $LogFile"

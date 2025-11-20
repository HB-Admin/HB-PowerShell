<#
.SYNOPSIS
    Performs a comprehensive cleanup of the ConfigMgr/SCCM Content Library on a site server or distribution point.

.DESCRIPTION
    This script:
        • Checks if ContentLibraryCleanup.exe is already running to avoid multiple instances.
        • Ensures log and report folders exist.
        • Executes ContentLibraryCleanup.exe with safe default or optional deep cleanup.
        • Generates logs for all operations in C:\HB-Powershell\Logs.
        • Generates a summary report in C:\HB-Powershell\Reports.

.PARAMETER CleanupExePath
    Path to ContentLibraryCleanup.exe (default: E:\ContentLibraryCleanup.exe)

.PARAMETER LogPath
    Path to store ContentLibraryCleanup logs (default: E:\ContentLibraryCleanupLogs\)

.PARAMETER DeepCleanup
    Switch to enable aggressive/deep cleanup.

.EXAMPLE
    .\Cleanup-ContentLibrary.ps1

.EXAMPLE
    .\Cleanup-ContentLibrary.ps1 -DeepCleanup

.NOTES
    Author: Harman Badesha
    Date:   2025-11-20
    Version: 1.0
#>

param(
    [string]$CleanupExePath = "E:\ContentLibraryCleanup.exe",
    [string]$LogPath = "E:\ContentLibraryCleanupLogs\",
    [switch]$DeepCleanup
)

# ================================
#   LOGGING INITIALIZATION
# ================================
$ScriptLogPath = "C:\HB-Powershell\Logs"
$ReportPath = "C:\HB-Powershell\Reports"

if (-not (Test-Path $ScriptLogPath)) { New-Item -Path $ScriptLogPath -ItemType Directory -Force | Out-Null }
if (-not (Test-Path $ReportPath)) { New-Item -Path $ReportPath -ItemType Directory -Force | Out-Null }
if (-not (Test-Path $LogPath)) { New-Item -Path $LogPath -ItemType Directory -Force | Out-Null }

$LogFile = Join-Path $ScriptLogPath "Cleanup-ContentLibrary_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-Log {
    param([string]$Message)
    Add-Content -Path $LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`t$Message"
}

Write-Log "===== Starting Cleanup-ContentLibrary.ps1 ====="

# ================================
#   CHECK IF CLEANUP IS RUNNING
# ================================
if (Get-Process -Name "ContentLibraryCleanup" -ErrorAction SilentlyContinue) {
    Write-Output "ContentLibraryCleanup.exe is already running. Skipping execution."
    Write-Log "Cleanup tool already running. Exiting script."
    exit
}

# ================================
#   VERIFY EXECUTABLE
# ================================
if (-not (Test-Path $CleanupExePath)) {
    Write-Log "ERROR: ContentLibraryCleanup.exe not found at $CleanupExePath"
    throw "ContentLibraryCleanup.exe not found. Please verify the path."
}
Write-Log "ContentLibraryCleanup.exe found at $CleanupExePath"

# ================================
#   BUILD ARGUMENTS
# ================================
$Arguments = "/dp localhost /delete /q /log `"$LogPath`""

if ($DeepCleanup) {
    Write-Log "Deep cleanup enabled."
    $Arguments += " /deep"
}
else {
    Write-Log "Standard cleanup enabled."
}

# ================================
#   EXECUTE CLEANUP
# ================================
try {
    Write-Log "Executing ContentLibraryCleanup.exe with arguments: $Arguments"
    Start-Process -FilePath $CleanupExePath -ArgumentList $Arguments -Wait
    Write-Log "ContentLibraryCleanup.exe execution completed successfully."
}
catch {
    Write-Log "ERROR executing ContentLibraryCleanup.exe: $_"
    throw "Failed to execute ContentLibraryCleanup.exe"
}

# ================================
#   REPORT GENERATION
# ================================
$ReportFile = Join-Path $ReportPath "CleanupContentLibraryReport_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
$ReportContent = @(
    "Cleanup executed on: $(Get-Date)",
    "Executable path: $CleanupExePath",
    "Log path: $LogPath",
    "Deep cleanup enabled: $($DeepCleanup.IsPresent)"
)
$ReportContent | Out-File -FilePath $ReportFile -Force

Write-Log "Report saved to $ReportFile"
Write-Log "===== Cleanup-ContentLibrary.ps1 completed successfully ====="
Write-Output "Content Library Cleanup completed. Report: $ReportFile"

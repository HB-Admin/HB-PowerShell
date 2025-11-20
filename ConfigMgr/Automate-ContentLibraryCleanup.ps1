<#
.SYNOPSIS
    Automates the cleanup of the ConfigMgr/SCCM Content Library using the built-in ContentLibraryCleanup.exe tool.
    Ensures only one instance runs at a time, schedules the cleanup task, and maintains logs for audit purposes.

.DESCRIPTION
    This script:
        • Checks if ContentLibraryCleanup.exe is already running and exits if so.
        • Ensures the log folder exists.
        • Configures a scheduled task to run the cleanup weekly (default: Saturday at 00:00).
        • Runs the cleanup executable with proper arguments and logging.
        • Logs all actions in C:\HB-Powershell\Logs and saves execution report to C:\HB-Powershell\Reports.

.PARAMETER CleanupExePath
    Path to ContentLibraryCleanup.exe (default: E:\ContentLibraryCleanup.exe)

.PARAMETER LogPath
    Path to store logs (default: E:\ContentLibraryCleanupLogs\)

.PARAMETER TaskUser
    Optional: user account to run the scheduled task. Defaults to SYSTEM.

.PARAMETER TaskName
    Optional: name of the scheduled task. Defaults to "ConfigMgr Content Library Cleanup"

.EXAMPLE
    .\Automate-ContentLibraryCleanup.ps1

.EXAMPLE
    .\Automate-ContentLibraryCleanup.ps1 -CleanupExePath "D:\CM\ContentLibraryCleanup.exe" -LogPath "D:\CMLogs\"

.NOTES
    Author: Harman Badesha
    Date:   2025-11-20
    Version: 1.0
#>

param(
    [string]$CleanupExePath = "E:\ContentLibraryCleanup.exe",
    [string]$LogPath = "E:\ContentLibraryCleanupLogs\",
    [string]$TaskUser = "SYSTEM",
    [string]$TaskName = "ConfigMgr Content Library Cleanup"
)

# ================================
#   LOGGING INITIALIZATION
# ================================
$ScriptLogPath = "C:\HB-Powershell\Logs"
$ReportPath = "C:\HB-Powershell\Reports"

if (-not (Test-Path $ScriptLogPath)) { New-Item -Path $ScriptLogPath -ItemType Directory -Force | Out-Null }
if (-not (Test-Path $ReportPath)) { New-Item -Path $ReportPath -ItemType Directory -Force | Out-Null }
if (-not (Test-Path $LogPath)) { New-Item -Path $LogPath -ItemType Directory -Force | Out-Null }

$LogFile = Join-Path $ScriptLogPath "Automate-ContentLibraryCleanup_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-Log {
    param([string]$Message)
    Add-Content -Path $LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`t$Message"
}

Write-Log "===== Starting Automate-ContentLibraryCleanup.ps1 ====="

# ================================
#   CHECK IF CLEANUP IS RUNNING
# ================================
if (Get-Process -Name "ContentLibraryCleanup" -ErrorAction SilentlyContinue) {
    Write-Output "Cleanup tool already running. Skipping execution."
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
#   CREATE SCHEDULED TASK
# ================================
try {
    $taskAction = New-ScheduledTaskAction -Execute $CleanupExePath -Argument "/dp localhost /delete /q /log `"$LogPath`""
    $taskTrigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Saturday -At 00:00
    $taskPath = "\Microsoft\Configuration Manager\"

    # Remove existing task if present
    if (Get-ScheduledTask -TaskName $TaskName -TaskPath $taskPath -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -TaskPath $taskPath -Confirm:$false
        Write-Log "Existing scheduled task '$TaskName' removed."
    }

    Register-ScheduledTask -Action $taskAction -Trigger $taskTrigger -User $TaskUser -RunLevel Highest -TaskName $TaskName -TaskPath $taskPath -Force
    Write-Log "Scheduled task '$TaskName' created successfully under $TaskUser."
}
catch {
    Write-Log "ERROR creating scheduled task: $_"
    throw "Failed to create scheduled task."
}

# ================================
#   EXECUTE CLEANUP IMMEDIATELY
# ================================
try {
    Write-Log "Executing ContentLibraryCleanup.exe..."
    Start-Process -FilePath $CleanupExePath -ArgumentList "/dp localhost /delete /q /log `"$LogPath`"" -Wait
    Write-Log "ContentLibraryCleanup.exe execution completed successfully."
}
catch {
    Write-Log "ERROR executing ContentLibraryCleanup.exe: $_"
    throw "Failed to execute ContentLibraryCleanup.exe"
}

# ================================
#   REPORT GENERATION
# ================================
$ReportFile = Join-Path $ReportPath "ContentLibraryCleanupReport_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
"ContentLibraryCleanup executed successfully on $(Get-Date)" | Out-File -FilePath $ReportFile
Write-Log "Report saved to $ReportFile"

Write-Log "===== Automate-ContentLibraryCleanup.ps1 completed ====="
Write-Output "Content Library Cleanup automation completed. Report: $ReportFile"

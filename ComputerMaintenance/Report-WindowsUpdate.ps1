<#
.SYNOPSIS
    Generate a Windows Update report for the local machine.

.DESCRIPTION
    - Lists installed and pending updates.
    - Logs report to C:\Reports.

.EXAMPLE
    .\Report-WindowsUpdate.ps1

.NOTES
    Author : HB-Admin
    Run as Administrator.
#>

# Ensure output folder exists
$OutputFolder = "C:\Reports"
if (-not (Test-Path $OutputFolder)) { New-Item -Path $OutputFolder -ItemType Directory -Force | Out-Null }

$ReportFile = Join-Path $OutputFolder ("WindowsUpdate_Report_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".txt")

function Write-Log {
    param([string]$Message)
    $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $line = "$ts $Message"
    Write-Host $line
    Add-Content -Path $ReportFile -Value $line
}

Write-Log "INFO: Starting Windows Update report on $(hostname)"

try {
    # Windows Update session
    $updateSession = New-Object -ComObject Microsoft.Update.Session
    $updateSearcher = $updateSession.CreateUpdateSearcher()
    $searchResult = $updateSearcher.Search("IsInstalled=0 or IsInstalled=1")

    Write-Log "INFO: Total updates found: $($searchResult.Updates.Count)"

    foreach ($update in $searchResult.Updates) {
        $status = if ($update.IsInstalled) { "Installed" } else { "Pending" }
        $kbid   = ($update.KBArticleIDs -join ", ")
        Write-Log "$status - $($update.Title) (KB: $kbid)"
    }

    Write-Log "INFO: Report saved to $ReportFile"
} catch {
    Write-Log "ERROR: Failed to generate report - $_"
}

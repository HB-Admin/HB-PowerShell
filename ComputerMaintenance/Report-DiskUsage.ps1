<#
.SYNOPSIS
    Generates a detailed disk usage report.

.DESCRIPTION
    Scans all filesystem drives and reports:
    - Total size
    - Used space
    - Free space
    - Percentage used
    - Warning indicators for > 80% usage
    Outputs to console, CSV, or HTML.

.PARAMETER OutputPath
    Path to save CSV/HTML report.

.PARAMETER Html
    Output HTML instead of CSV.

.EXAMPLE
    .\Report-DiskUsage.ps1

.EXAMPLE
    .\Report-DiskUsage.ps1 -OutputPath C:\Reports\Disk.csv

#>

[CmdletBinding()]
param(
    [string]$OutputPath,
    [switch]$Html
)

$drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used -gt 0 }

$report = foreach ($d in $drives) {
    $total = $d.Used + $d.Free
    $pct   = [math]::Round(($d.Used / $total) * 100, 2)

    [pscustomobject]@{
        Drive     = $d.Name
        TotalGB   = [math]::Round($total / 1GB, 2)
        UsedGB    = [math]::Round($d.Used / 1GB, 2)
        FreeGB    = [math]::Round($d.Free / 1GB, 2)
        Percent   = $pct
        Status    = if ($pct -ge 80) { "WARNING" } else { "OK" }
    }
}

$report | Format-Table -AutoSize

if ($OutputPath) {
    if ($Html) {
        $report | ConvertTo-Html -Title "Disk Usage Report" |
            Set-Content -Path $OutputPath
    }
    else {
        $report | Export-Csv -Path $OutputPath -NoTypeInformation
    }

    Write-Host "Report saved to $OutputPath" -ForegroundColor Green
}

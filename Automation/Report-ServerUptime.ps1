<#
.SYNOPSIS
    Generates uptime report for servers.

.DESCRIPTION
    Reports system uptime by calculating the difference between current time
    and last boot timestamp using Win32_OperatingSystem CIM object.

.PARAMETER ComputerList
    TXT file with server names.

.PARAMETER OutputCsv
    Path to save report.

.EXAMPLE
    .\Report-ServerUptime.ps1 -ComputerList servers.txt -OutputCsv uptime.csv

.NOTES
    Author  : HB-Admin
    Created : 2025-02-19
    Version : 1.0
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [string]$ComputerList,

    [Parameter(Mandatory)]
    [string]$OutputCsv
)

$servers = Get-Content $ComputerList
$report = @()

foreach ($server in $servers) {
    Write-Host "Checking uptime on $server..."

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $server
        $lastBoot = $os.LastBootUpTime
        $uptime   = (Get-Date) - $lastBoot

        $report += [PSCustomObject]@{
            ComputerName = $server
            LastBootTime = $lastBoot
            UptimeDays   = [math]::Round($uptime.TotalDays, 2)
        }
    }
    catch {
        Write-Warning "Failed to connect to $server"
    }
}

$report | Export-Csv -Path $OutputCsv -NoTypeInformation
Write-Host "Server uptime report generated: $OutputCsv"

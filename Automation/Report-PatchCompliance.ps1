<#
.SYNOPSIS
    Generates a Windows patch compliance report.

.DESCRIPTION
    Collects hotfix data, installation dates, pending reboot status,
    and last Windows Update time for all servers in a provided list.

.PARAMETER ComputerList
    TXT file containing server names.

.PARAMETER OutputCsv
    Output CSV path.

.EXAMPLE
    .\Report-PatchCompliance.ps1 -ComputerList servers.txt -OutputCsv patches.csv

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

if (!(Test-Path $ComputerList)) {
    throw "Computer list file not found."
}

$servers = Get-Content $ComputerList
$results = @()

foreach ($server in $servers) {

    Write-Host "Processing $server..."

    $hotfixes = Get-HotFix -ComputerName $server -ErrorAction SilentlyContinue
    $lastWU = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\Results\Install" -ErrorAction SilentlyContinue)."LastSuccessTime"

    # Check reboot requirement
    $pending = Test-Path "\\$server\c$\Windows\WinSxS\pending.xml"

    $results += [PSCustomObject]@{
        ComputerName = $server
        HotFixCount  = $hotfixes.Count
        LastWUDate   = $lastWU
        PendingReboot = $pending
        LastBootTime  = (Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $server).LastBootUpTime
    }
}

$results | Export-Csv -Path $OutputCsv -NoTypeInformation
Write-Host "Patch compliance report saved to $OutputCsv"

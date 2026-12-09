<#
.SYNOPSIS
    Export Intune-managed device inventory and compliance state.
.DESCRIPTION
    Reads managed devices through Microsoft Graph and exports useful inventory,
    ownership, OS, last-sync, and compliance fields. Requires Microsoft.Graph.DeviceManagement
    and DeviceManagementManagedDevices.Read.All.
.PARAMETER OutputPath
    CSV output path.
.PARAMETER ComplianceState
    Optional compliance state filter (compliant, noncompliant, unknown, etc.).
.EXAMPLE
    .\EntraID-DeviceComplianceExport.ps1 -ComplianceState noncompliant
#>
[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path $PSScriptRoot "..\Reports\ManagedDevice-Compliance-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv"),
    [ValidateSet('compliant','noncompliant','unknown','ingraceperiod','configmanager')][string]$ComplianceState
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$scriptName = 'EntraID-DeviceComplianceExport'
$logModule = Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $logModule) { Import-Module $logModule -Force }

try {
    Import-Module Microsoft.Graph.DeviceManagement -ErrorAction Stop
    if (-not (Get-MgContext)) {
        Connect-MgGraph -Scopes 'DeviceManagementManagedDevices.Read.All' -NoWelcome
    }
    $devices = Get-MgDeviceManagementManagedDevice -All
    if ($PSBoundParameters.ContainsKey('ComplianceState')) {
        $devices = $devices | Where-Object { $_.ComplianceState -eq $ComplianceState }
    }
    $report = $devices | Select-Object Id,DeviceName,UserPrincipalName,UserDisplayName,
        OperatingSystem,OsVersion,Model,Manufacturer,SerialNumber,DeviceType,
        ManagedDeviceOwnerType,ManagementAgent,ComplianceState,IsEncrypted,
        LastSyncDateTime,EnrolledDateTime,AzureAdDeviceId
    $directory = Split-Path -Parent $OutputPath
    if ($directory -and -not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null }
    $report | Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    Write-Log -Message "Exported $(@($report).Count) managed devices to $OutputPath." -Level INFO -ScriptName $scriptName
    Write-Output $report
}
catch {
    Write-Error "Device compliance export failed: $($_.Exception.Message)"
    if (Get-Command Write-ErrorLog -ErrorAction SilentlyContinue) { Write-Log -Level ERROR -Message $_.Exception.Message -ScriptName $scriptName }
    throw
}

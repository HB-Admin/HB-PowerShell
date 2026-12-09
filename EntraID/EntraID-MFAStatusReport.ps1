<#
.SYNOPSIS
    Export Microsoft Entra ID users' authentication-method registration status.
.DESCRIPTION
    Uses the Microsoft Graph authentication-method registration report. This reports
    registration/capability state; it does not prove that MFA was challenged at sign-in.
    Requires Microsoft.Graph.Reports and Reports.Read.All.
.PARAMETER OutputPath
    CSV destination. Defaults to a timestamped file in .\Reports.
.EXAMPLE
    .\EntraID-MFAStatusReport.ps1 -OutputPath .\Reports\MFA-Registration.csv
.NOTES
    Author: HB-Admin | Read-only report
#>
[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path $PSScriptRoot "..\Reports\EntraID-MFARegistration-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$scriptName = 'EntraID-MFAStatusReport'
$logModule = Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $logModule) { Import-Module $logModule -Force }

try {
    Import-Module Microsoft.Graph.Reports -ErrorAction Stop
    if (-not (Get-MgContext)) {
        Connect-MgGraph -Scopes 'Reports.Read.All' -NoWelcome
    }
    Write-Log -Message 'Retrieving authentication-method registration details.' -Level INFO -ScriptName $scriptName
    $records = Get-MgReportAuthenticationMethodUserRegistrationDetail -All |
        Select-Object Id, UserPrincipalName, UserDisplayName, IsMfaRegistered,
            IsMfaCapable, IsPasswordlessCapable, IsSsprRegistered,
            IsSsprEnabled, MethodsRegistered, LastUpdatedDateTime

    $directory = Split-Path -Parent $OutputPath
    if ($directory -and -not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null }
    $records | Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    Write-Log -Message "Exported $(@($records).Count) records to $OutputPath." -Level INFO -ScriptName $scriptName
    Write-Output $records
}
catch {
    Write-Error "MFA registration report failed: $($_.Exception.Message)"
    if (Get-Command Write-ErrorLog -ErrorAction SilentlyContinue) {
        Write-Log -Level ERROR -Message $_.Exception.Message -ScriptName $scriptName
    }
    throw
}

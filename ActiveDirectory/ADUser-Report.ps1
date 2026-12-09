<#
.SYNOPSIS
    Export a flexible report of AD user attributes to CSV or JSON.

.DESCRIPTION
    Query AD for users (filter or OU based) and export selected attributes to CSV/JSON.
    Useful for audits, license planning, or onboarding checks.

    Requires: ActiveDirectory module

.PARAMETER Filter
    An LDAP filter or { } scriptblock filter for Get-ADUser. Default: (objectClass=user)

.PARAMETER SearchBase
    DistinguishedName to scope search (e.g., "OU=Users,DC=contoso,DC=com").

.PARAMETER Attributes
    Comma-separated list of AD attributes to export. Default: SamAccountName,DisplayName,Mail,Department,Title,Enabled,LastLogonDate

.PARAMETER OutputCsv
    CSV output path (optional)

.PARAMETER OutputJson
    JSON output path (optional)

.EXAMPLE
    .\AD-User-Report.ps1 -SearchBase "OU=Employees,DC=contoso,DC=com" -OutputCsv .\reports\users.csv

.NOTES
    Author  : Harman Badesha (HB-Admin)
    Created : 2025-02-20
    Version : 1.0
#>

[CmdletBinding()]
param(
    [string] $Filter = "(objectClass=user)",
    [string] $SearchBase,
    [string[]] $Attributes = @("SamAccountName","DisplayName","Mail","Department","Title","Enabled","LastLogonDate"),
    [string] $OutputCsv,
    [string] $OutputJson
)

Import-Module ActiveDirectory -ErrorAction Stop
$modulePath = Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $modulePath) { Import-Module $modulePath -Force }
$scriptName = 'AD-User-Report'
Write-HBLog -Message "Starting $scriptName" -Level INFO -ScriptName $scriptName

# Get users
try {
    if ($SearchBase) {
        $users = Get-ADUser -LDAPFilter $Filter -SearchBase $SearchBase -Properties $Attributes -ResultSetSize 0 -ErrorAction Stop
    } else {
        $users = Get-ADUser -LDAPFilter $Filter -Properties $Attributes -ResultSetSize 0 -ErrorAction Stop
    }
} catch {
    Write-ErrorLog -Message "Failed to query AD users: $_" -ScriptName $scriptName
    throw
}

$report = $users | Select-Object $Attributes

if ($OutputCsv) {
    $directory = Split-Path -Parent $OutputCsv
    if ($directory -and -not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
    $report | Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Force -ErrorAction Stop
    Write-HBLog -Message "Exported CSV to $OutputCsv" -Level INFO -ScriptName $scriptName
}

if ($OutputJson) {
    $directory = Split-Path -Parent $OutputJson
    if ($directory -and -not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
    $report | ConvertTo-Json -Depth 5 | Out-File -FilePath $OutputJson -Encoding UTF8 -ErrorAction Stop
    Write-HBLog -Message "Exported JSON to $OutputJson" -Level INFO -ScriptName $scriptName
}

Write-HBLog -Message "Completed $scriptName (Exported $($report.Count) objects)" -Level INFO -ScriptName $scriptName
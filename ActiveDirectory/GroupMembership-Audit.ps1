<#
.SYNOPSIS
    Export group membership details for one or more groups.

.DESCRIPTION
    Accepts a list of group names (or a CSV) and exports membership to CSV or JSON.
    Includes support for nested group expansion and optional recursive membership enumeration.
    
    Requires ActiveDirectory module.

.PARAMETER Group
    One or more group SamAccountNames or distinguishedNames.

.PARAMETER InputCsv
    Optional CSV with header `GroupName` listing groups to audit.

.PARAMETER OutputPath
    Folder path where CSV/JSON reports will be written (default: .\Reports)

.PARAMETER Recurse
    If specified, expand nested groups recursively.

.EXAMPLE
    .\GroupMembership-Audit.ps1 -Group "Domain Admins","HR-Employees" -OutputPath .\Reports -Recurse

.EXAMPLE (CSV)
    .\GroupMembership-Audit.ps1 -InputCsv .\groups.csv -OutputPath .\Reports

.NOTES
    Author  : Harman Badesha (HB-Admin)
    Created : 2025-02-20
    Version : 1.0
#>

[CmdletBinding()]
param(
    [string[]] $Group,
    [string] $InputCsv,
    [string] $OutputPath = ".\Reports",
    [ValidateSet('CSV','JSON')][string]$OutputFormat = 'CSV',
    [switch] $Recurse
)

Import-Module ActiveDirectory -ErrorAction Stop
$modulePath = Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $modulePath) { Import-Module $modulePath -Force }

$scriptName = 'GroupMembership-Audit'
Write-Log -Message "Starting $scriptName" -Level INFO -ScriptName $scriptName

# Ensure output path exists
if (-not (Test-Path $OutputPath)) { New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null }

# If CSV provided, load groups
if ($InputCsv) {
    try {
        if (-not (Test-Path -LiteralPath $InputCsv -PathType Leaf)) { throw "Input CSV not found: $InputCsv" }
        $csv = @(Import-Csv -LiteralPath $InputCsv -ErrorAction Stop)
        if ($csv.Count -eq 0 -or 'GroupName' -notin $csv[0].PSObject.Properties.Name) {
            throw "Input CSV must contain at least one row and a 'GroupName' column."
        }
        $Group += $csv.GroupName
    } catch {
        Write-Log -Level ERROR -Message "Failed to read CSV ${InputCsv}: $_" -ScriptName $scriptName
        throw
    }
}

if (-not $Group -or $Group.Count -eq 0) {
    Write-Log -Level ERROR -Message "No groups specified" -ScriptName $scriptName
    throw "No groups specified"
}

foreach ($g in $Group) {
    Write-Log -Message "Auditing group $g" -Level INFO -ScriptName $scriptName
    try {
        $members = @(Get-ADGroupMember -Identity $g -Recursive:$Recurse -ErrorAction Stop)
        $output = $members | ForEach-Object {
            [PSCustomObject]@{
                Group         = $g
                MemberName    = $_.Name
                MemberType    = $_.objectClass
                SamAccountName= ($_ | Get-ADUser -Properties SamAccountName -ErrorAction SilentlyContinue).SamAccountName
                DistinguishedName = $_.DistinguishedName
            }
        }

        $csvPath = Join-Path $OutputPath ("GroupMembers_{0}_{1}.csv" -f ($g -replace '[\\/:*?"<>|]','_'), (Get-Date -Format yyyyMMddHHmmss))
        if ($OutputFormat -eq 'CSV') {
            $output | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Force -ErrorAction Stop
        } else {
            $jsonPath = [IO.Path]::ChangeExtension($csvPath, '.json')
            $output | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $jsonPath -Encoding UTF8 -ErrorAction Stop
            $csvPath = $jsonPath
        }
        Write-Log -Message "Exported members for $g to $csvPath" -Level INFO -ScriptName $scriptName
    } catch {
        Write-Log -Level ERROR -Message "Failed to audit group ${g}: $_" -ScriptName $scriptName
    }
}

Write-Log -Message "Completed $scriptName" -Level INFO -ScriptName $scriptName

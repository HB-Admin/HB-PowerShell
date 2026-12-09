<#
.SYNOPSIS
    Audit Entra ID groups and their direct membership.
.DESCRIPTION
    Exports one row per group member, including group properties and member type.
    This is a direct-membership inventory, not a transitive/nested membership expansion.
    Requires Microsoft.Graph.Groups and Group.Read.All.
.PARAMETER OutputPath
    CSV output path.
.PARAMETER IncludeEmptyGroups
    Include a row for groups with no direct members.
.EXAMPLE
    .\EntraID-GroupAuditReport.ps1 -IncludeEmptyGroups
#>
[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path $PSScriptRoot "..\Reports\EntraID-GroupAudit-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv"),
    [switch]$IncludeEmptyGroups
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$scriptName = 'EntraID-GroupAuditReport'
$logModule = Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $logModule) { Import-Module $logModule -Force }

try {
    Import-Module Microsoft.Graph.Groups -ErrorAction Stop
    if (-not (Get-MgContext)) { Connect-MgGraph -Scopes 'Group.Read.All' -NoWelcome }
    $groups = Get-MgGroup -All -Property Id,DisplayName,Description,Mail,MailEnabled,SecurityEnabled,GroupTypes,MembershipRule
    $rows = foreach ($group in $groups) {
        $members = @(Get-MgGroupMember -GroupId $group.Id -All)
        if ($members.Count -eq 0 -and $IncludeEmptyGroups) {
            [pscustomobject]@{
                GroupName=$group.DisplayName; GroupId=$group.Id; GroupType=($group.GroupTypes -join ';')
                Mail=$group.Mail; MailEnabled=$group.MailEnabled; SecurityEnabled=$group.SecurityEnabled
                MemberName=$null; MemberId=$null; MemberType=$null; Membership='Empty'
            }
        }
        foreach ($member in $members) {
            $type = $member.AdditionalProperties.'@odata.type'
            [pscustomobject]@{
                GroupName=$group.DisplayName; GroupId=$group.Id; GroupType=($group.GroupTypes -join ';')
                Mail=$group.Mail; MailEnabled=$group.MailEnabled; SecurityEnabled=$group.SecurityEnabled
                MemberName=$member.AdditionalProperties.displayName
                MemberId=$member.Id; MemberType=$type; Membership='Direct'
            }
        }
    }
    $directory = Split-Path -Parent $OutputPath
    if ($directory -and -not (Test-Path -LiteralPath $directory -PathType Container)) { New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null }
    @($rows) | Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    Write-Log -Message "Audited $(@($groups).Count) groups; exported $(@($rows).Count) rows to $OutputPath." -Level INFO -ScriptName $scriptName
    Write-Output $rows
}
catch {
    Write-Error "Group audit failed: $($_.Exception.Message)"
    if (Get-Command Write-ErrorLog -ErrorAction SilentlyContinue) { Write-Log -Level ERROR -Message $_.Exception.Message -ScriptName $scriptName }
    throw
}

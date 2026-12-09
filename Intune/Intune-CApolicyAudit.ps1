<#
.SYNOPSIS
    Export Microsoft Entra Conditional Access policies for audit.
.DESCRIPTION
    Reads policy definitions and selected conditions/grant/session controls.
    This does not evaluate policy impact or guarantee that a policy is enforced.
    Requires Microsoft.Graph.Identity.SignIns and Policy.Read.All.
.PARAMETER OutputPath
    CSV report destination.
.EXAMPLE
    .\Intune-CApolicyAudit.ps1 -OutputPath .\Reports\ConditionalAccess.csv
#>
[CmdletBinding()]
param([string]$OutputPath=(Join-Path $PSScriptRoot "..\Reports\ConditionalAccess-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv"))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    Import-Module Microsoft.Graph.Identity.SignIns -ErrorAction Stop
    if(-not(Get-MgContext)){Connect-MgGraph -Scopes 'Policy.Read.All' -NoWelcome}
    $policies=Get-MgIdentityConditionalAccessPolicy -All
    $report=$policies|ForEach-Object{
        [pscustomobject]@{
            DisplayName=$_.DisplayName;Id=$_.Id;State=$_.State
            CreatedDateTime=$_.CreatedDateTime;ModifiedDateTime=$_.ModifiedDateTime
            IncludedUsers=($_.Conditions.Users.IncludeUsers -join ';')
            ExcludedUsers=($_.Conditions.Users.ExcludeUsers -join ';')
            IncludedGroups=($_.Conditions.Users.IncludeGroups -join ';')
            ExcludedGroups=($_.Conditions.Users.ExcludeGroups -join ';')
            IncludedApplications=($_.Conditions.Applications.IncludeApplications -join ';')
            ExcludedApplications=($_.Conditions.Applications.ExcludeApplications -join ';')
            ClientAppTypes=($_.Conditions.ClientAppTypes -join ';')
            GrantControls=($_.GrantControls.BuiltInControls -join ';')
            Operator=$_.GrantControls.Operator
            SessionControls=($_.SessionControls|ConvertTo-Json -Depth 8 -Compress)
        }
    }
    $dir=Split-Path -Parent $OutputPath
    if($dir -and -not(Test-Path $dir)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    $report|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    $report
}
catch {
    $message = $_.Exception.Message
    Write-Error "Conditional Access audit failed: $message"
    throw
}

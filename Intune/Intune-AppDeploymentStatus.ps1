<#
.SYNOPSIS
    Export Intune mobile application installation status by device and user.
.DESCRIPTION
    Uses Microsoft Graph device app management mobile app install status reports.
    Requires Microsoft.Graph.DeviceManagement and DeviceManagementApps.Read.All.
.PARAMETER OutputPath
    CSV destination.
.PARAMETER AppId
    Optional Intune mobile app ID to filter results.
.EXAMPLE
    .\Intune-AppDeploymentStatus.ps1 -OutputPath .\Reports\AppStatus.csv
#>
[CmdletBinding()]
param(
    [string]$OutputPath=(Join-Path $PSScriptRoot "..\Reports\Intune-AppInstallStatus-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv"),
    [string]$AppId
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    Import-Module Microsoft.Graph.DeviceManagement -ErrorAction Stop
    if(-not(Get-MgContext)){Connect-MgGraph -Scopes 'DeviceManagementApps.Read.All' -NoWelcome}
    $apps=if($AppId){@(Get-MgDeviceAppManagementMobileApp -MobileAppId $AppId)}else{@(Get-MgDeviceAppManagementMobileApp -All)}
    $rows=foreach($app in $apps){
        try{
            $statuses=Get-MgDeviceAppManagementMobileAppDeviceStatus -MobileAppId $app.Id -All -ErrorAction Stop
            foreach($status in $statuses){
                [pscustomobject]@{
                    AppName=$app.DisplayName;AppId=$app.Id;DeviceName=$status.DeviceName
                    UserPrincipalName=$status.UserPrincipalName;DeviceId=$status.DeviceId
                    InstallState=$status.InstallState;InstallStateDetail=$status.InstallStateDetail
                    LastSyncDateTime=$status.LastSyncDateTime;ErrorCode=$status.ErrorCode
                }
            }
        }catch{Write-Warning "Could not retrieve status for $($app.DisplayName): $($_.Exception.Message)"}
    }
    $dir=Split-Path -Parent $OutputPath
    if($dir -and -not(Test-Path $dir)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    @($rows)|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    $rows
}catch{Write-Error "Intune app status report failed: $($_.Exception.Message)";throw}

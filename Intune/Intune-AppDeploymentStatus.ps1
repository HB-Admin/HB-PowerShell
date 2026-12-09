<#
.SYNOPSIS
    Export Intune mobile app installation status by device and user.
.DESCRIPTION
    Lists Intune mobile apps using the Microsoft Graph PowerShell SDK and retrieves
    per-device install status through the Microsoft Graph beta API.
    Beta API behavior can change. Requires DeviceManagementApps.Read.All.
.PARAMETER OutputPath
    CSV destination.
.PARAMETER AppId
    Optional Intune mobile app ID to filter results.
.EXAMPLE
    .\Intune-AppDeploymentStatus.ps1 -OutputPath .\Reports\AppStatus.csv
#>
[CmdletBinding()]
param(
    [string]$OutputPath=(Join-Path (Join-Path $PSScriptRoot '..\Reports') ("Intune-AppInstallStatus-{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))),
    [string]$AppId
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    Import-Module Microsoft.Graph.Authentication -ErrorAction Stop
    Import-Module Microsoft.Graph.Devices.CorporateManagement -ErrorAction Stop
    if(-not (Get-MgContext)){Connect-MgGraph -Scopes 'DeviceManagementApps.Read.All' -NoWelcome}
    $apps=if($AppId){@(Get-MgDeviceAppManagementMobileApp -MobileAppId $AppId -ErrorAction Stop)}else{@(Get-MgDeviceAppManagementMobileApp -All -ErrorAction Stop)}
    $rows=foreach($app in $apps){
        try{
            $uri="https://graph.microsoft.com/beta/deviceAppManagement/mobileApps/$($app.Id)/deviceStatuses"
            do{
                $response=Invoke-MgGraphRequest -Method GET -Uri $uri -OutputType PSObject -ErrorAction Stop
                foreach($status in $response.value){
                    [pscustomobject]@{
                        AppName=$app.DisplayName
                        AppId=$app.Id
                        DeviceName=$status.deviceName
                        UserPrincipalName=$status.userPrincipalName
                        DeviceId=$status.deviceId
                        InstallState=$status.installState
                        InstallStateDetail=$status.installStateDetail
                        LastSyncDateTime=$status.lastSyncDateTime
                        ErrorCode=$status.errorCode
                    }
                }
                $uri=$response.'@odata.nextLink'
            }while($uri)
        }catch{Write-Warning "Could not retrieve status for $($app.DisplayName): $($_.Exception.Message)"}
    }
    $directory=Split-Path -Parent $OutputPath
    if($directory -and -not(Test-Path $directory)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
    @($rows)|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    $rows
}catch{Write-Error "Intune app status report failed: $($_.Exception.Message)";throw}

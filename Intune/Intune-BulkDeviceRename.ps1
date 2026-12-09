<#
.SYNOPSIS
    Rename Intune-managed Windows devices using a CSV mapping.
.DESCRIPTION
    Calls the Microsoft Graph beta setDeviceName action for each managed device.
    The action requires DeviceManagementManagedDevices.PrivilegedOperations.All.
    Beta APIs can change; validate against a pilot device before broad use.
.PARAMETER CsvPath
    CSV containing DeviceId (Intune managedDevice ID) and NewName columns.
.EXAMPLE
    .\Intune-BulkDeviceRename.ps1 -CsvPath .\rename.csv -WhatIf
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param([Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$CsvPath)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    Import-Module Microsoft.Graph.Authentication -ErrorAction Stop
    if(-not (Get-MgContext)){
        Connect-MgGraph -Scopes 'DeviceManagementManagedDevices.PrivilegedOperations.All' -NoWelcome
    }
    $context=Get-MgContext
    if('DeviceManagementManagedDevices.PrivilegedOperations.All' -notin $context.Scopes){
        throw 'The current Graph session lacks DeviceManagementManagedDevices.PrivilegedOperations.All. Reconnect with the required scope.'
    }
    $rows=@(Import-Csv -Path $CsvPath -ErrorAction Stop)
    if(-not $rows.Count){throw 'CSV contains no rows.'}
    foreach($column in 'DeviceId','NewName'){
        if($column -notin $rows[0].PSObject.Properties.Name){throw "CSV is missing required column '$column'."}
    }
    $duplicateNames=@($rows | Group-Object -Property { ([string]$_.NewName).Trim().ToUpperInvariant() } | Where-Object { $_.Name -and $_.Count -gt 1 })
    if($duplicateNames.Count){
        throw "CSV contains duplicate target device name(s): $($duplicateNames.Name -join ', '). Each target name must be unique."
    }
    foreach($row in $rows){
        $deviceId=([string]$row.DeviceId).Trim()
        $newName=([string]$row.NewName).Trim()
        if([string]::IsNullOrWhiteSpace($deviceId) -or [string]::IsNullOrWhiteSpace($newName)){
            Write-Warning 'Skipping row with missing DeviceId or NewName.';continue
        }
        if($newName.Length -gt 15 -or $newName -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9-]{0,13}[A-Za-z0-9])?$'){
            Write-Warning "Skipping '$newName': use a valid Windows computer name (1-15 letters, numbers, or internal hyphens).";continue
        }
        if($PSCmdlet.ShouldProcess($deviceId,"Set Intune device name to '$newName'")){
            try{
                $uri="https://graph.microsoft.com/beta/deviceManagement/managedDevices/$deviceId/setDeviceName"
                $body=@{deviceName=$newName}
                Invoke-MgGraphRequest -Method POST -Uri $uri -Body $body -ContentType 'application/json' -ErrorAction Stop | Out-Null
                [pscustomobject]@{DeviceId=$deviceId;NewName=$newName;Success=$true;Error=$null}
            }catch{
                [pscustomobject]@{DeviceId=$deviceId;NewName=$newName;Success=$false;Error=$_.Exception.Message}
            }
        }
    }
}catch{
    Write-Error "Bulk device rename failed: $($_.Exception.Message)"
    throw
}

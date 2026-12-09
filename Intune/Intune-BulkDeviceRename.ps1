<#
.SYNOPSIS
    Rename Intune-managed Windows devices using a CSV mapping.
.DESCRIPTION
    Uses Microsoft Graph to update managed device names. The CSV must contain DeviceId
    (Intune managedDevice ID) and NewName. Use -WhatIf to preview. Requires
    Microsoft.Graph.DeviceManagement and DeviceManagementManagedDevices.ReadWrite.All.
.PARAMETER CsvPath
    CSV containing DeviceId and NewName columns.
.EXAMPLE
    .\Intune-BulkDeviceRename.ps1 -CsvPath .\rename.csv -WhatIf
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param([Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$CsvPath)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    Import-Module Microsoft.Graph.DeviceManagement -ErrorAction Stop
    if(-not(Get-MgContext)){Connect-MgGraph -Scopes 'DeviceManagementManagedDevices.ReadWrite.All' -NoWelcome}
    $rows=@(Import-Csv -Path $CsvPath)
    if(-not $rows.Count){throw 'CSV contains no rows.'}
    foreach($column in 'DeviceId','NewName'){
        if($column -notin $rows[0].PSObject.Properties.Name){throw "CSV is missing required column '$column'."}
    }
    foreach($row in $rows){
        if([string]::IsNullOrWhiteSpace($row.DeviceId) -or [string]::IsNullOrWhiteSpace($row.NewName)){Write-Warning 'Skipping row with missing DeviceId or NewName.';continue}
        if($row.NewName.Length -gt 15){Write-Warning "Skipping '$($row.NewName)': Windows computer names must be 15 characters or fewer.";continue}
        if($PSCmdlet.ShouldProcess($row.DeviceId,"Rename managed device to '$($row.NewName)'")){
            try{Update-MgDeviceManagementManagedDevice -ManagedDeviceId $row.DeviceId -DeviceName $row.NewName -ErrorAction Stop;[pscustomobject]@{DeviceId=$row.DeviceId;NewName=$row.NewName;Success=$true;Error=$null}}
            catch{[pscustomobject]@{DeviceId=$row.DeviceId;NewName=$row.NewName;Success=$false;Error=$_.Exception.Message}}
        }
    }
}catch{Write-Error "Bulk device rename failed: $($_.Exception.Message)";throw}

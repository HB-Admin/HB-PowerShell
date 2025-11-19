<#
.SYNOPSIS
    Find and optionally disable or move inactive AD user accounts.

.DESCRIPTION
    Searches AD for user accounts that have not logged on for a configurable number of days.
    Supports reporting only (DryRun), disabling accounts, and moving them to a quarantine OU.

    Requires: ActiveDirectory module and read access to lastLogonTimestamp property.


.PARAMETER DaysInactive
    Number of days of inactivity to consider an account stale. Default 90.

.PARAMETER QuarantineOU
    DistinguishedName of the OU to move disabled/stale accounts to (optional).

.PARAMETER Disable
    Switch. If provided, disable the found accounts.

.PARAMETER DryRun
    Switch. If present, actions are only logged and not applied.

.PARAMETER OutputCsv
    Optional CSV path to export the list of stale accounts.

.EXAMPLE
    .\InactiveAccount-Cleanup.ps1 -DaysInactive 120 -QuarantineOU "OU=Disabled,DC=contoso,DC=com" -Disable -DryRun

.NOTES
    Author  : Harman Badesha (HB-Admin)
    Created : 2025-02-20
    Version : 1.0
#>
#>
[CmdletBinding()]
param(
    [int] $DaysInactive = 90,
    [string] $QuarantineOU,
    [switch] $Disable,
    [switch] $DryRun,
    [string] $OutputCsv
)

Import-Module ActiveDirectory -ErrorAction Stop
$modulePath = Join-Path $PSScriptRoot '..\modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $modulePath) { Import-Module $modulePath -Force }

$scriptName = 'InactiveAccount-Cleanup'
Write-Log -Message "Starting $scriptName (DaysInactive=$DaysInactive, DryRun=$DryRun)" -Level INFO -ScriptName $scriptName

# Calculate cutoff
$cutoff = (Get-Date).AddDays(-$DaysInactive)

# Get users with lastLogonTimestamp older than cutoff
# Using lastLogonTimestamp (replicated) - convert to DateTime
$staleUsers = Get-ADUser -Filter { Enabled -eq $true } -Properties lastLogonTimestamp,LastLogonDate | Where-Object {
    $ldt = $_.LastLogonDate
    if ($ldt) { $ldt -lt $cutoff } else { $true } # if no value, consider stale
}

Write-Log -Message "Found $($staleUsers.Count) potentially stale accounts" -Level INFO -ScriptName $scriptName

# Export if requested
if ($OutputCsv) {
    $staleUsers | Select-Object SamAccountName,Name,DistinguishedName,LastLogonDate | Export-Csv -Path $OutputCsv -NoTypeInformation -Force
    Write-Log -Message "Exported stale accounts to $OutputCsv" -Level INFO -ScriptName $scriptName
}

foreach ($u in $staleUsers) {
    Write-Log -Message "Processing $($u.SamAccountName) lastLogon=$($u.LastLogonDate)" -Level DEBUG -ScriptName $scriptName

    if ($DryRun) {
        if ($Disable) { Write-Log -Message "DryRun: Would disable $($u.SamAccountName)" -Level INFO -ScriptName $scriptName }
        if ($QuarantineOU) { Write-Log -Message "DryRun: Would move $($u.SamAccountName) to $QuarantineOU" -Level INFO -ScriptName $scriptName }
        continue
    }

    if ($Disable) {
        try {
            Disable-ADAccount -Identity $u -ErrorAction Stop
            Write-Log -Message "Disabled $($u.SamAccountName)" -Level INFO -ScriptName $scriptName
        } catch {
            Write-ErrorLog -Message "Failed to disable $($u.SamAccountName): $_" -ScriptName $scriptName
        }
    }

    if ($QuarantineOU) {
        try {
            Move-ADObject -Identity $u.DistinguishedName -TargetPath $QuarantineOU -ErrorAction Stop
            Write-Log -Message "Moved $($u.SamAccountName) to $QuarantineOU" -Level INFO -ScriptName $scriptName
        } catch {
            Write-ErrorLog -Message "Failed to move $($u.SamAccountName): $_" -ScriptName $scriptName
        }
    }
}

Write-Log -Message "Completed $scriptName" -Level INFO -ScriptName $scriptName

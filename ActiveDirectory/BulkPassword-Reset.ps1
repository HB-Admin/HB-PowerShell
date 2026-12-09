<#
.SYNOPSIS
    Bulk reset user passwords and optionally force password change at next logon.

.DESCRIPTION
    Reads a CSV or list of SamAccountNames and applies a new password, optionally forcing the user to change
    the password at next logon. Can email results if SMTP is configured.

CSV schema:
    SamAccountName, ForceChange

.PARAMETERS
    -InputCsv: path to CSV
    -DefaultPassword: securestring or prompt (used when NewPassword not provided)
    -ForceChange: switch to set PasswordNeverExpires / or set change on next logon
    -DryRun: no changes applied

.EXAMPLE
    .\BulkPassword-Reset-.ps1 -InputCsv .\pw-reset.csv -DryRun

.NOTES
    Author  : Harman Badesha (HB-Admin)
    Created : 2025-02-20
    Version : 1.0
#>

[CmdletBinding()]
param(
    [string] $InputCsv,
    [System.Security.SecureString] $DefaultPassword,
    [switch] $ForceChange,
    [switch] $DryRun,
    [string] $OutputCsv
)

Import-Module ActiveDirectory -ErrorAction Stop
$modulePath = Join-Path $PSScriptRoot '..\modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $modulePath) { Import-Module $modulePath -Force }
$scriptName = 'Password-Reset-Bulk'
Write-Log -Message "Starting $scriptName (DryRun=$DryRun)" -Level INFO -ScriptName $scriptName

if (-not $DryRun -and -not $DefaultPassword) {
    $DefaultPassword = Read-Host "Enter default password (secure)" -AsSecureString
    if (-not $DefaultPassword -or $DefaultPassword.Length -eq 0) { throw "A non-empty password is required." }
}

$entries = @()
if ($InputCsv) {
    $entries = Import-Csv -Path $InputCsv
} else {
    Write-ErrorLog -Message "InputCsv is required" -ScriptName $scriptName
    throw "InputCsv is required"
}

$results = @()
foreach ($e in $entries) {
    $sam = ([string]$e.SamAccountName).Trim()
    if ([string]::IsNullOrWhiteSpace($sam)) {
        Write-Warning "Skipping CSV row with an empty SamAccountName."
        continue
    }
    if ($e.PSObject.Properties.Name -contains 'NewPassword' -and -not [string]::IsNullOrWhiteSpace([string]$e.NewPassword)) {
        throw "Plain-text NewPassword values in the CSV are not supported. Supply the password securely through -DefaultPassword or the secure prompt."
    }
    $newPass = $DefaultPassword
    $entryForceChange = $ForceChange.IsPresent
    if (-not $entryForceChange -and $e.PSObject.Properties.Name -contains 'ForceChange' -and -not [string]::IsNullOrWhiteSpace([string]$e.ForceChange)) {
        try { $entryForceChange = [System.Convert]::ToBoolean([string]$e.ForceChange) }
        catch { throw "Invalid ForceChange value '$($e.ForceChange)' for account '$sam'. Use true or false." }
    }
    Write-Log -Message "Processing password reset for $sam" -Level INFO -ScriptName $scriptName

    if ($DryRun) {
        Write-Log -Message "DryRun: would reset password for $sam" -Level INFO -ScriptName $scriptName
        $results += [PSCustomObject]@{ SamAccountName=$sam; Status="DryRun" }
        continue
    }

    try {
        Set-ADAccountPassword -Identity $sam -Reset -NewPassword $newPass -ErrorAction Stop
        if ($entryForceChange) {
            Set-ADUser -Identity $sam -ChangePasswordAtLogon $true -ErrorAction Stop
        }
        Write-Log -Message "Reset password for $sam" -Level INFO -ScriptName $scriptName
        $results += [PSCustomObject]@{ SamAccountName=$sam; Status="Success" }
    } catch {
        Write-ErrorLog -Message "Failed to reset ${sam}: $_" -ScriptName $scriptName
        $results += [PSCustomObject]@{ SamAccountName=$sam; Status="Failed"; Error = $_.Exception.Message }
    }
}

if ($OutputCsv) {
    $results | Export-Csv -Path $OutputCsv -NoTypeInformation -Force
    Write-Log -Message "Exported results to $OutputCsv" -Level INFO -ScriptName $scriptName
}

Write-Log -Message "Completed $scriptName" -Level INFO -ScriptName $scriptName

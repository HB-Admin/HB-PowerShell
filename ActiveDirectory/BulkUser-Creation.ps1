<#
.SYNOPSIS
    Create AD user accounts from a CSV file, assign to an OU, and add to groups.
.DESCRIPTION
    Creates disabled accounts by default. Supports -DryRun and standard -WhatIf.
    Requires the ActiveDirectory module and appropriate AD privileges.
.CSV-SCHEMA
    SamAccountName, GivenName, Surname, DisplayName, UserPrincipalName, OU, Groups, Title, Department
    Groups is a semicolon-separated list of existing group names or distinguished names.
#>
[CmdletBinding(SupportsShouldProcess=$true, ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$CsvPath,
    [System.Security.SecureString]$InitialPassword,
    [switch]$EnableAccounts,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory -ErrorAction Stop
$modulePath = Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $modulePath) { Import-Module $modulePath -Force }
$scriptName = 'BulkUser-Creation'
Write-Log -Message "Starting $scriptName (DryRun=$($DryRun.IsPresent))" -Level INFO -ScriptName $scriptName

if (-not (Test-Path $CsvPath -PathType Leaf)) { throw "CSV file not found: $CsvPath" }
$users = @(Import-Csv -Path $CsvPath -ErrorAction Stop)
if ($users.Count -eq 0) { throw 'CSV contains no user records.' }
$required = 'SamAccountName','GivenName','Surname','UserPrincipalName','OU'
foreach ($column in $required) {
    if ($column -notin $users[0].PSObject.Properties.Name) { throw "CSV is missing required column '$column'." }
}

foreach ($u in $users) {
    $sam = ([string]$u.SamAccountName).Trim()
    $upn = ([string]$u.UserPrincipalName).Trim()
    $dnOU = ([string]$u.OU).Trim()
    if ([string]::IsNullOrWhiteSpace($sam) -or [string]::IsNullOrWhiteSpace($upn) -or [string]::IsNullOrWhiteSpace($dnOU)) {
        Write-Warning 'Skipping row with missing SamAccountName, UserPrincipalName, or OU.'
        continue
    }
    $display = if ($u.DisplayName) { $u.DisplayName } else { "$($u.GivenName) $($u.Surname)".Trim() }
    $groups = if ($u.Groups) { @($u.Groups -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) } else { @() }

    if ($DryRun) {
        Write-Log -Message "DryRun: would create $sam ($upn) in $dnOU and add groups: $($groups -join ', ')" -Level INFO -ScriptName $scriptName
        continue
    }
    if (-not $PSCmdlet.ShouldProcess($sam, "Create AD user in '$dnOU'")) { continue }

    try {
        $existing = Get-ADUser -Filter "SamAccountName -eq '$($sam.Replace("'","''"))'" -ErrorAction Stop
        if ($existing) {
            Write-Log -Message "User $sam already exists; skipping." -Level WARN -ScriptName $scriptName
            continue
        }
        if (-not $InitialPassword) {
            $InitialPassword = Read-Host 'Enter initial password for new accounts' -AsSecureString
            if (-not $InitialPassword -or $InitialPassword.Length -eq 0) { throw 'An initial password is required.' }
        }
        $newParams = @{
            SamAccountName=$sam; Name=$display; GivenName=$u.GivenName; Surname=$u.Surname
            DisplayName=$display; UserPrincipalName=$upn; Path=$dnOU
            Enabled=$false; AccountPassword=$InitialPassword; ErrorAction='Stop'
        }
        if ($u.Title) { $newParams.Title = $u.Title }
        if ($u.Department) { $newParams.Department = $u.Department }
        New-ADUser @newParams
        Write-Log -Message "Created disabled user $sam." -Level INFO -ScriptName $scriptName

        foreach ($group in $groups) {
            try {
                Add-ADGroupMember -Identity $group -Members $sam -ErrorAction Stop
                Write-Log -Message "Added $sam to group $group." -Level INFO -ScriptName $scriptName
            } catch {
                Write-ErrorLog -Message "Failed to add $sam to group $group: $($_.Exception.Message)" -ScriptName $scriptName
            }
        }
        if ($EnableAccounts) {
            Enable-ADAccount -Identity $sam -ErrorAction Stop
            Write-Log -Message "Enabled account $sam." -Level INFO -ScriptName $scriptName
        }
    } catch {
        Write-ErrorLog -Message "Error processing $sam: $($_.Exception.Message)" -ScriptName $scriptName
        Write-Error "Failed to process $sam: $($_.Exception.Message)"
    }
}
Write-Log -Message "Completed $scriptName." -Level INFO -ScriptName $scriptName

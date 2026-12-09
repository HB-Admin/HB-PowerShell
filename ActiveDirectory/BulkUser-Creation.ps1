<#
.SYNOPSIS
    Create AD user accounts from a CSV file, assign to OU and add to groups.

.DESCRIPTION
    Reads a CSV of new user definitions and creates user accounts in Active Directory.
    Supports setting initial password (secure prompt), optional enabling, OU placement,
    group membership, and license note field. Uses Logging-Utility for consistent logs.

    Requires: ActiveDirectory module, appropriate AD privileges


.CSV-SCHEMA (header row expected):
    SamAccountName, GivenName, Surname, DisplayName, UserPrincipalName, OU, Groups, Title, Department

    - OU must be the distinguishedName or an AD path like "OU=Users,DC=contoso,DC=com"
    - Groups is a semicolon-separated list of existing group SamAccountNames or distinguishedNames

.PARAMETER CsvPath
    Path to CSV file with new user definitions (required).

.PARAMETER InitialPassword
    If provided, will be used as the initial password for all created accounts.
    If omitted, script prompts for a secure password.

.PARAMETER EnableAccounts
    Switch. If present, enable the AD account after creation.

.PARAMETER DryRun
    Switch. If present, nothing is written to AD; operations are simulated and logged.

.EXAMPLE
    .\BulkUser-Creation.ps1 -CsvPath .\newusers.csv -InitialPassword (Read-Host -AsSecureString "Password") -EnableAccounts -DryRun

.NOTES
    Author  : Harman Badesha (HB-Admin)
    Created : 2025-02-20
    Version : 1.0
#>

[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [Parameter(Mandatory=$true)] [string] $CsvPath,
    [Parameter()] [System.Security.SecureString] $InitialPassword,
    [switch] $EnableAccounts,
    [switch] $DryRun
)

# Import AD module
Import-Module ActiveDirectory -ErrorAction Stop

# Import logging module (relative)
$modulePath = Join-Path $PSScriptRoot '..\modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $modulePath) { Import-Module $modulePath -Force }

$scriptName = 'BulkUser-Creation'
Write-Log -Message "Starting $scriptName (DryRun=$($DryRun.IsPresent))" -Level INFO -ScriptName $scriptName

if (-not (Test-Path $CsvPath)) {
    Write-ErrorLog -Message "CSV file not found: $CsvPath" -ScriptName $scriptName
    throw "CSV file not found: $CsvPath"
}

# Ask for password if not provided
if (-not $InitialPassword) {
    Write-Log -Message "Prompting for initial password" -Level INFO -ScriptName $scriptName
    $InitialPassword = Read-Host "Enter initial password for new accounts" -AsSecureString
}

# Read CSV
try {
    $users = Import-Csv -Path $CsvPath
} catch {
    Write-ErrorLog -Message "Failed to read CSV: $_" -ScriptName $scriptName
    throw
}

foreach ($u in $users) {
    $sam = $u.SamAccountName
    $upn = $u.UserPrincipalName
    $dnOU = $u.OU
    $display = if ($u.DisplayName) { $u.DisplayName } else { "$($u.GivenName) $($u.Surname)" }
    $groups = if ($u.Groups) { $u.Groups -split ';' } else { @() }

    # Build New-ADUser parameters
    $newParams = @{
        SamAccountName   = $sam
        Name             = $display
        GivenName        = $u.GivenName
        Surname          = $u.Surname
        DisplayName      = $display
        UserPrincipalName= $upn
        Path             = $dnOU
        Enabled          = $false
        AccountPassword  = $InitialPassword
    }

    Write-Log -Message "Preparing to create user $sam in OU $dnOU" -Level INFO -ScriptName $scriptName

    if ($DryRun) {
        Write-Log -Message "DryRun: Would create user $sam with UPN $upn" -Level INFO -ScriptName $scriptName
        continue
    }

    try {
        if (Get-ADUser -Filter { SamAccountName -eq $sam } -ErrorAction SilentlyContinue) {
            Write-Log -Message "User $sam already exists; skipping creation." -Level WARN -ScriptName $scriptName
        } else {
            New-ADUser @newParams -ErrorAction Stop
            Write-Log -Message "Created user $sam" -Level INFO -ScriptName $scriptName

            if ($EnableAccounts) {
                Enable-ADAccount -Identity $sam -ErrorAction Stop
                Write-Log -Message "Enabled account $sam" -Level INFO -ScriptName $scriptName
            }

            # Add to groups
            foreach ($g in $groups) {
                try {
                    Add-ADGroupMember -Identity $g -Members $sam -ErrorAction Stop
                    Write-Log -Message "Added $sam to group $g" -Level INFO -ScriptName $scriptName
                } catch {
                    Write-ErrorLog -Message "Failed to add $sam to group ${g}: $_" -ScriptName $scriptName
                }
            }
        }
    } catch {
        Write-ErrorLog -Message "Error creating user ${sam}: $_" -ScriptName $scriptName
    }
}

Write-Log -Message "Completed $scriptName" -Level INFO -ScriptName $scriptName

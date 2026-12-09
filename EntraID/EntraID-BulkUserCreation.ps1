<#
.SYNOPSIS
    Provision Entra ID users from a CSV file using Microsoft Graph.
.DESCRIPTION
    Creates cloud-only member users from a CSV. Accounts are disabled by default;
    use -EnableAccount to enable newly created users. Existing UPNs are skipped.
    Use -WhatIf to preview. Requires Microsoft.Graph.Users and User.ReadWrite.All.
.CSV SCHEMA
    DisplayName,UserPrincipalName,MailNickname,GivenName,Surname,Department,JobTitle,UsageLocation
.PARAMETER CsvPath
    CSV containing user records.
.PARAMETER EnableAccount
    Enable each successfully created account. Omit to leave accounts disabled.
.EXAMPLE
    .\EntraID-BulkUserCreation.ps1 -CsvPath .\new-users.csv -WhatIf
.EXAMPLE
    .\EntraID-BulkUserCreation.ps1 -CsvPath .\new-users.csv -EnableAccount
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$CsvPath,
    [switch]$EnableAccount
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$scriptName = 'EntraID-BulkUserCreation'
$logModule = Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $logModule) { Import-Module $logModule -Force }

try {
    Import-Module Microsoft.Graph.Users -ErrorAction Stop
    if (-not (Get-MgContext)) { Connect-MgGraph -Scopes 'User.ReadWrite.All' -NoWelcome }
    $users = @(Import-Csv -Path $CsvPath)
    if ($users.Count -eq 0) { throw 'The CSV contains no user records.' }

    $requiredColumns = 'DisplayName','UserPrincipalName','MailNickname'
    foreach ($column in $requiredColumns) {
        if ($column -notin $users[0].PSObject.Properties.Name) {
            throw "CSV is missing required column '$column'."
        }
    }

    foreach ($user in $users) {
        foreach ($field in $requiredColumns) {
            if ([string]::IsNullOrWhiteSpace($user.$field)) {
                Write-Warning "Skipping row with empty $field."
                continue
            }
        }
        if ([string]::IsNullOrWhiteSpace($user.UserPrincipalName) -or
            [string]::IsNullOrWhiteSpace($user.DisplayName) -or
            [string]::IsNullOrWhiteSpace($user.MailNickname)) { continue }

        $existing = Get-MgUser -Filter "userPrincipalName eq '$($user.UserPrincipalName.Replace("'","''"))'" -Property Id -ErrorAction Stop
        if ($existing) {
            Write-Warning "User $($user.UserPrincipalName) already exists; skipping."
            continue
        }

        $password = Read-Host "Enter temporary password for $($user.UserPrincipalName)" -AsSecureString
        $passwordText = [System.Net.NetworkCredential]::new('', $password).Password
        $body = @{
            accountEnabled = [bool]$EnableAccount
            displayName = $user.DisplayName
            mailNickname = $user.MailNickname
            userPrincipalName = $user.UserPrincipalName
            passwordProfile = @{ forceChangePasswordNextSignIn = $true; password = $passwordText }
        }
        foreach ($mapping in @{givenName='GivenName';surname='Surname';department='Department';jobTitle='JobTitle';usageLocation='UsageLocation'}.GetEnumerator()) {
            if (-not [string]::IsNullOrWhiteSpace($user.($mapping.Value))) {
                $body[$mapping.Key] = $user.($mapping.Value)
            }
        }

        if ($PSCmdlet.ShouldProcess($user.UserPrincipalName, 'Create Entra ID user')) {
            try {
                $created = New-MgUser -BodyParameter $body -ErrorAction Stop
                Write-Log -Message "Created user $($user.UserPrincipalName) (Id=$($created.Id))." -ScriptName $scriptName
            }
            catch {
                Write-Error "Failed to create $($user.UserPrincipalName): $($_.Exception.Message)"
                if (Get-Command Write-ErrorLog -ErrorAction SilentlyContinue) {
                    Write-ErrorLog -Message "Failed to create $($user.UserPrincipalName): $($_.Exception.Message)" -ScriptName $scriptName
                }
            }
            finally {
                $passwordText = $null
                $password = $null
                $body.passwordProfile.password = $null
            }
        }
    }
}
catch {
    Write-Error "Bulk provisioning failed: $($_.Exception.Message)"
    if (Get-Command Write-ErrorLog -ErrorAction SilentlyContinue) { Write-ErrorLog -Message $_.Exception.Message -ScriptName $scriptName }
    throw
}

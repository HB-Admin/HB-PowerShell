<#
.SYNOPSIS
    Provision Entra ID users from a CSV file using Microsoft Graph.
.DESCRIPTION
    Creates cloud-only member users. Accounts are disabled by default.
    Use -WhatIf to preview without prompting for passwords or creating users.
    Specify -TenantId explicitly; the connected tenant and User.ReadWrite.All scope are validated.
    Requires Microsoft.Graph.Users and User.ReadWrite.All.
.CSV SCHEMA
    DisplayName,UserPrincipalName,MailNickname,GivenName,Surname,Department,JobTitle,UsageLocation
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$CsvPath,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$scriptName='EntraID-BulkUserCreation'
$logModule=Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if(Test-Path $logModule){Import-Module $logModule -Force}
try{
    Import-Module Microsoft.Graph.Users -ErrorAction Stop
    if(-not (Get-MgContext)){Connect-MgGraph -TenantId $TenantId -Scopes 'User.ReadWrite.All' -NoWelcome}
    $graphContext=Get-MgContext
    if($graphContext.TenantId -ne $TenantId){throw "Connected tenant '$($graphContext.TenantId)' does not match requested tenant '$TenantId'. Reconnect to the intended tenant before provisioning."}
    if('User.ReadWrite.All' -notin $graphContext.Scopes){throw 'The current Graph session lacks User.ReadWrite.All. Reconnect with the required scope.'}
    $users=@(Import-Csv -Path $CsvPath -ErrorAction Stop)
    if(-not $users.Count){throw 'The CSV contains no user records.'}
    $required='DisplayName','UserPrincipalName','MailNickname'
    foreach($column in $required){if($column -notin $users[0].PSObject.Properties.Name){throw "CSV is missing required column '$column'."}}
    foreach($user in $users){
        $missing=@($required|Where-Object{[string]::IsNullOrWhiteSpace([string]$user.$_)})
        if($missing.Count){Write-Warning "Skipping row: missing $($missing -join ', ').";continue}
        $upn=([string]$user.UserPrincipalName).Trim()
        $escapedUpn=$upn.Replace("'","''")
        $existing=Get-MgUser -Filter "userPrincipalName eq '$escapedUpn'" -Property Id -ErrorAction Stop
        if($existing){Write-Warning "User $upn already exists; skipping.";continue}
        if(-not $PSCmdlet.ShouldProcess($upn,'Create Entra ID user')){continue}
        $securePassword=Read-Host "Enter temporary password for $upn" -AsSecureString
        if(-not $securePassword -or $securePassword.Length -eq 0){throw "A temporary password is required for $upn."}
        $passwordText=[System.Net.NetworkCredential]::new('', $securePassword).Password
        $body=@{accountEnabled=[bool]$EnableAccount;displayName=$user.DisplayName;mailNickname=$user.MailNickname;userPrincipalName=$upn;passwordProfile=@{forceChangePasswordNextSignIn=$true;password=$passwordText}}
        foreach($mapping in @{givenName='GivenName';surname='Surname';department='Department';jobTitle='JobTitle';usageLocation='UsageLocation'}.GetEnumerator()){
            if(-not [string]::IsNullOrWhiteSpace([string]$user.($mapping.Value))){$body[$mapping.Key]=$user.($mapping.Value)}
        }
        try{
            $created=New-MgUser -BodyParameter $body -ErrorAction Stop
            Write-HBLog -Message "Created user $upn (Id=$($created.Id))." -Level INFO -ScriptName $scriptName
        }catch{
            Write-Error "Failed to create ${upn}: $($_.Exception.Message)"
            if(Get-Command Write-ErrorLog -ErrorAction SilentlyContinue){Write-ErrorLog -Message "Failed to create ${upn}: $($_.Exception.Message)" -ScriptName $scriptName}
        }finally{$passwordText=$null;$securePassword=$null;$body.passwordProfile.password=$null}
    }
}catch{
    Write-Error "Bulk provisioning failed: $($_.Exception.Message)"
    if(Get-Command Write-ErrorLog -ErrorAction SilentlyContinue){Write-ErrorLog -Message $_.Exception.Message -ScriptName $scriptName}
    throw
}
)][string]$TenantId,
    [switch]$EnableAccount
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$scriptName='EntraID-BulkUserCreation'
$logModule=Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if(Test-Path $logModule){Import-Module $logModule -Force}
try{
    Import-Module Microsoft.Graph.Users -ErrorAction Stop
    if(-not (Get-MgContext)){Connect-MgGraph -Scopes 'User.ReadWrite.All' -NoWelcome}
    $users=@(Import-Csv -Path $CsvPath -ErrorAction Stop)
    if(-not $users.Count){throw 'The CSV contains no user records.'}
    $required='DisplayName','UserPrincipalName','MailNickname'
    foreach($column in $required){if($column -notin $users[0].PSObject.Properties.Name){throw "CSV is missing required column '$column'."}}
    foreach($user in $users){
        $missing=@($required|Where-Object{[string]::IsNullOrWhiteSpace([string]$user.$_)})
        if($missing.Count){Write-Warning "Skipping row: missing $($missing -join ', ').";continue}
        $upn=([string]$user.UserPrincipalName).Trim()
        $escapedUpn=$upn.Replace("'","''")
        $existing=Get-MgUser -Filter "userPrincipalName eq '$escapedUpn'" -Property Id -ErrorAction Stop
        if($existing){Write-Warning "User $upn already exists; skipping.";continue}
        if(-not $PSCmdlet.ShouldProcess($upn,'Create Entra ID user')){continue}
        $securePassword=Read-Host "Enter temporary password for $upn" -AsSecureString
        if(-not $securePassword -or $securePassword.Length -eq 0){throw "A temporary password is required for $upn."}
        $passwordText=[System.Net.NetworkCredential]::new('', $securePassword).Password
        $body=@{accountEnabled=[bool]$EnableAccount;displayName=$user.DisplayName;mailNickname=$user.MailNickname;userPrincipalName=$upn;passwordProfile=@{forceChangePasswordNextSignIn=$true;password=$passwordText}}
        foreach($mapping in @{givenName='GivenName';surname='Surname';department='Department';jobTitle='JobTitle';usageLocation='UsageLocation'}.GetEnumerator()){
            if(-not [string]::IsNullOrWhiteSpace([string]$user.($mapping.Value))){$body[$mapping.Key]=$user.($mapping.Value)}
        }
        try{
            $created=New-MgUser -BodyParameter $body -ErrorAction Stop
            Write-HBLog -Message "Created user $upn (Id=$($created.Id))." -Level INFO -ScriptName $scriptName
        }catch{
            Write-Error "Failed to create ${upn}: $($_.Exception.Message)"
            if(Get-Command Write-ErrorLog -ErrorAction SilentlyContinue){Write-ErrorLog -Message "Failed to create ${upn}: $($_.Exception.Message)" -ScriptName $scriptName}
        }finally{$passwordText=$null;$securePassword=$null;$body.passwordProfile.password=$null}
    }
}catch{
    Write-Error "Bulk provisioning failed: $($_.Exception.Message)"
    if(Get-Command Write-ErrorLog -ErrorAction SilentlyContinue){Write-ErrorLog -Message $_.Exception.Message -ScriptName $scriptName}
    throw
}

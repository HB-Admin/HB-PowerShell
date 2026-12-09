<#
.SYNOPSIS
    Bulk reset AD user passwords and optionally require a password change at next logon.
.DESCRIPTION
    Reads SamAccountName and optional ForceChange values from CSV. Passwords are
    supplied only as SecureString or through a secure prompt; plaintext CSV passwords
    are rejected. Use -WhatIf or -DryRun to preview without changing accounts.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateScript({Test-Path -LiteralPath $_ -PathType Leaf})][string]$InputCsv,
    [System.Security.SecureString]$DefaultPassword,
    [switch]$ForceChange,
    [switch]$DryRun,
    [string]$OutputCsv
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module ActiveDirectory -ErrorAction Stop
$modulePath=Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if(Test-Path $modulePath){Import-Module $modulePath -Force -ErrorAction Stop}
$scriptName='Password-Reset-Bulk'
$entries=@(Import-Csv -LiteralPath $InputCsv -ErrorAction Stop)
if(-not $entries.Count){throw 'Input CSV contains no records.'}
if('SamAccountName' -notin $entries[0].PSObject.Properties.Name){throw "Input CSV must contain a 'SamAccountName' column."}
$results=[System.Collections.Generic.List[object]]::new()
foreach($entry in $entries){
    $sam=([string]$entry.SamAccountName).Trim()
    if([string]::IsNullOrWhiteSpace($sam)){Write-Warning 'Skipping row with empty SamAccountName.';continue}
    if($entry.PSObject.Properties.Name -contains 'NewPassword' -and -not [string]::IsNullOrWhiteSpace([string]$entry.NewPassword)){
        throw "Plain-text NewPassword values are not supported. Use -DefaultPassword or the secure prompt."
    }
    $entryForceChange=$ForceChange.IsPresent
    if(-not $entryForceChange -and $entry.PSObject.Properties.Name -contains 'ForceChange' -and -not [string]::IsNullOrWhiteSpace([string]$entry.ForceChange)){
        try{$entryForceChange=[System.Convert]::ToBoolean([string]$entry.ForceChange)}
        catch{throw "Invalid ForceChange value for '$sam'. Use true or false."}
    }
    if($DryRun){$results.Add([pscustomobject]@{SamAccountName=$sam;Status='DryRun';Error=$null});continue}
    if(-not $PSCmdlet.ShouldProcess($sam,'Reset Active Directory account password')){
        $results.Add([pscustomobject]@{SamAccountName=$sam;Status='NotProcessed';Error='Action was not approved or -WhatIf was specified.'})
        continue
    }
    if(-not $DefaultPassword){
        $DefaultPassword=Read-Host 'Enter the new password (input is secure)' -AsSecureString
        if(-not $DefaultPassword -or $DefaultPassword.Length -eq 0){throw 'A non-empty password is required.'}
    }
    try{
        Set-ADAccountPassword -Identity $sam -Reset -NewPassword $DefaultPassword -ErrorAction Stop
        if($entryForceChange){
            try{
                Set-ADUser -Identity $sam -ChangePasswordAtLogon $true -ErrorAction Stop
                $results.Add([pscustomobject]@{SamAccountName=$sam;Status='Success';Error=$null})
            }catch{
                $results.Add([pscustomobject]@{SamAccountName=$sam;Status='PasswordResetButForceChangeFailed';Error=$_.Exception.Message})
            }
        }else{$results.Add([pscustomobject]@{SamAccountName=$sam;Status='Success';Error=$null})}
    }catch{
        $results.Add([pscustomobject]@{SamAccountName=$sam;Status='Failed';Error=$_.Exception.Message})
        Write-Log -Level ERROR -Message "Failed to reset $($sam): $($_.Exception.Message)" -ScriptName $scriptName
    }
}
if($OutputCsv){
    $directory=Split-Path -Parent $OutputCsv
    if($directory -and -not(Test-Path $directory)){New-Item -ItemType Directory -Path $directory -Force -ErrorAction Stop|Out-Null}
    $results|Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Force -ErrorAction Stop
}
$results

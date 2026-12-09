<#
.SYNOPSIS
    Find and optionally disable or quarantine inactive AD user accounts.
.DESCRIPTION
    Uses replicated LastLogonDate and WhenCreated. Accounts that have never logged on
    are considered inactive only when the account itself is older than DaysInactive.
    Supports -DryRun and standard -WhatIf. Review the report before applying changes.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [ValidateRange(1,3650)][int]$DaysInactive=90,
    [string]$QuarantineOU,
    [switch]$Disable,
    [switch]$DryRun,
    [string]$OutputCsv
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module ActiveDirectory -ErrorAction Stop
$modulePath=Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if(Test-Path $modulePath){Import-Module $modulePath -Force}
$scriptName='InactiveAccount-Cleanup'
$cutoff=(Get-Date).AddDays(-$DaysInactive)
Write-Log -Message "Starting $scriptName; cutoff=$cutoff DryRun=$DryRun" -Level INFO -ScriptName $scriptName
if($QuarantineOU){Get-ADOrganizationalUnit -Identity $QuarantineOU -ErrorAction Stop|Out-Null}
$staleUsers=@(Get-ADUser -Filter {Enabled -eq $true} -Properties LastLogonDate,WhenCreated,LastLogonTimestamp | Where-Object {
    if($_.LastLogonDate){$_.LastLogonDate -lt $cutoff}else{$_.WhenCreated -lt $cutoff}
})
Write-Log -Message "Found $($staleUsers.Count) potentially inactive accounts." -Level INFO -ScriptName $scriptName
if($OutputCsv){
    $directory=Split-Path -Parent $OutputCsv
    if($directory -and -not(Test-Path $directory)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
    $staleUsers|Select-Object SamAccountName,Name,DistinguishedName,WhenCreated,LastLogonDate|Export-Csv -Path $OutputCsv -NoTypeInformation -Force
}
foreach($user in $staleUsers){
    Write-Log -Message "Candidate $($user.SamAccountName); created=$($user.WhenCreated); lastLogon=$($user.LastLogonDate)" -Level INFO -ScriptName $scriptName
    if($DryRun){Write-Log -Message "DryRun: would process $($user.SamAccountName)." -Level INFO -ScriptName $scriptName;continue}
    if($Disable -and $PSCmdlet.ShouldProcess($user.SamAccountName,'Disable inactive AD account')){
        try{Disable-ADAccount -Identity $user -ErrorAction Stop;Write-Log -Message "Disabled $($user.SamAccountName)." -Level INFO -ScriptName $scriptName}
        catch{Write-ErrorLog -Message "Failed to disable $($user.SamAccountName): $_" -ScriptName $scriptName}
    }
    if($QuarantineOU -and $PSCmdlet.ShouldProcess($user.DistinguishedName,"Move inactive account to $QuarantineOU")){
        try{Move-ADObject -Identity $user.DistinguishedName -TargetPath $QuarantineOU -ErrorAction Stop;Write-Log -Message "Moved $($user.SamAccountName) to $QuarantineOU." -Level INFO -ScriptName $scriptName}
        catch{Write-ErrorLog -Message "Failed to move $($user.SamAccountName): $_" -ScriptName $scriptName}
    }
}
Write-Log -Message "Completed $scriptName." -Level INFO -ScriptName $scriptName

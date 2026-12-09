<#
.SYNOPSIS
    Find and optionally disable or quarantine inactive AD user accounts.
.DESCRIPTION
    Uses replicated LastLogonDate and WhenCreated. Accounts that have never logged on
    are considered inactive only when the account itself is older than DaysInactive.
    Supports -DryRun and standard -WhatIf. Write operations require -SearchBase to scope
    changes to an explicitly approved OU. Review the report before applying changes.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [ValidateRange(1,3650)][int]$DaysInactive=90,
    [string]$QuarantineOU,
    [string]$SearchBase,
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
if(($Disable -or $QuarantineOU) -and -not $SearchBase){
    throw 'Specify -SearchBase when disabling or quarantining accounts so changes are limited to an explicitly approved OU.'
}
if($SearchBase){Get-ADOrganizationalUnit -Identity $SearchBase -ErrorAction Stop|Out-Null}
$cutoff=(Get-Date).AddDays(-$DaysInactive)
Write-Log -Message "Starting $scriptName; cutoff=$cutoff DryRun=$DryRun" -Level INFO -ScriptName $scriptName
if($QuarantineOU){Get-ADOrganizationalUnit -Identity $QuarantineOU -ErrorAction Stop|Out-Null}
$userQuery=@{Filter={Enabled -eq $true};Properties=@('LastLogonDate','WhenCreated','LastLogonTimestamp');ErrorAction='Stop'}
if($SearchBase){$userQuery.SearchBase=$SearchBase}
$staleUsers=@(Get-ADUser @userQuery | Where-Object {
    if($_.LastLogonDate){$_.LastLogonDate -lt $cutoff}else{$_.WhenCreated -lt $cutoff}
})
Write-Log -Message "Found $($staleUsers.Count) potentially inactive accounts." -Level INFO -ScriptName $scriptName
$results=[System.Collections.Generic.List[object]]::new()
foreach($user in $staleUsers){
    $disableStatus='NotRequested'
    $moveStatus='NotRequested'
    $errors=[System.Collections.Generic.List[string]]::new()
    Write-Log -Message "Candidate $($user.SamAccountName); created=$($user.WhenCreated); lastLogon=$($user.LastLogonDate)" -Level INFO -ScriptName $scriptName
    if($DryRun){
        if($Disable){$disableStatus='DryRun'}
        if($QuarantineOU){$moveStatus='DryRun'}
    } else {
        if($Disable){
            if($PSCmdlet.ShouldProcess($user.SamAccountName,'Disable inactive AD account')){
                try {
                    Disable-ADAccount -Identity $user -ErrorAction Stop
                    $disableStatus='Disabled'
                    Write-Log -Message "Disabled $($user.SamAccountName)." -Level INFO -ScriptName $scriptName
                } catch {
                    $disableStatus='Failed'
                    $errors.Add("Disable: $($_.Exception.Message)")
                    Write-Log -Level ERROR -Message "Failed to disable $($user.SamAccountName): $_" -ScriptName $scriptName
                }
            } else {$disableStatus='NotApproved'}
        }
        if($QuarantineOU){
            if($PSCmdlet.ShouldProcess($user.DistinguishedName,"Move inactive account to $QuarantineOU")){
                try {
                    Move-ADObject -Identity $user.DistinguishedName -TargetPath $QuarantineOU -ErrorAction Stop
                    $moveStatus='Moved'
                    Write-Log -Message "Moved $($user.SamAccountName) to $QuarantineOU." -Level INFO -ScriptName $scriptName
                } catch {
                    $moveStatus='Failed'
                    $errors.Add("Move: $($_.Exception.Message)")
                    Write-Log -Level ERROR -Message "Failed to move $($user.SamAccountName): $_" -ScriptName $scriptName
                }
            } else {$moveStatus='NotApproved'}
        }
    }
    $results.Add([pscustomobject]@{
        SamAccountName=$user.SamAccountName
        DistinguishedName=$user.DistinguishedName
        WhenCreated=$user.WhenCreated
        LastLogonDate=$user.LastLogonDate
        DisableStatus=$disableStatus
        MoveStatus=$moveStatus
        Error=($errors -join ' | ')
    })
}
if($OutputCsv){
    $directory=Split-Path -Parent $OutputCsv
    if($directory -and -not(Test-Path -LiteralPath $directory -PathType Container)){
        New-Item -ItemType Directory -Path $directory -Force -ErrorAction Stop|Out-Null
    }
    $results|Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Force -ErrorAction Stop
}
$results
Write-Log -Message "Completed $scriptName." -Level INFO -ScriptName $scriptName

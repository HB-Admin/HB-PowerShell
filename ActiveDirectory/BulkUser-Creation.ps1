<#
.SYNOPSIS
    Create AD user accounts from a CSV file, assign to an OU, and add to groups.
.DESCRIPTION
    Creates disabled accounts by default. Supports -DryRun and standard -WhatIf.
    Group memberships are validated before account creation. If membership assignment
    fails, the account remains disabled and the result identifies the remediation needed.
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
$ErrorActionPreference='Stop'
Import-Module ActiveDirectory -ErrorAction Stop
$modulePath=Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if(Test-Path $modulePath){Import-Module $modulePath -Force -ErrorAction Stop}
$scriptName='BulkUser-Creation'
if(-not(Test-Path -LiteralPath $CsvPath -PathType Leaf)){throw "CSV file not found: $CsvPath"}
$users=@(Import-Csv -LiteralPath $CsvPath -ErrorAction Stop)
if(-not $users.Count){throw 'CSV contains no user records.'}
$required='SamAccountName','GivenName','Surname','UserPrincipalName','OU'
foreach($column in $required){if($column -notin $users[0].PSObject.Properties.Name){throw "CSV is missing required column '$column'."}}
$results=[System.Collections.Generic.List[object]]::new()
foreach($u in $users){
    $sam=([string]$u.SamAccountName).Trim();$upn=([string]$u.UserPrincipalName).Trim();$dnOU=([string]$u.OU).Trim()
    if([string]::IsNullOrWhiteSpace($sam) -or [string]::IsNullOrWhiteSpace($upn) -or [string]::IsNullOrWhiteSpace($dnOU)){
        $results.Add([pscustomobject]@{SamAccountName=$sam;Status='Skipped';Details='Missing SamAccountName, UserPrincipalName, or OU.'});continue
    }
    $display=if($u.DisplayName){([string]$u.DisplayName).Trim()}else{"$($u.GivenName) $($u.Surname)".Trim()}
    $groups=if($u.Groups){@($u.Groups -split ';'|ForEach-Object{$_.Trim()}|Where-Object{$_})}else{@()}
    if($DryRun){$results.Add([pscustomobject]@{SamAccountName=$sam;Status='DryRun';Details="Would create in $dnOU and add groups: $($groups -join ', ')"});continue}
    if(-not $PSCmdlet.ShouldProcess($sam,"Create disabled AD user in '$dnOU'")){
        $results.Add([pscustomobject]@{SamAccountName=$sam;Status='NotProcessed';Details='Action was not approved or -WhatIf was specified.'})
        continue
    }
    try{
        Get-ADOrganizationalUnit -Identity $dnOU -ErrorAction Stop|Out-Null
        if(Get-ADUser -Filter "SamAccountName -eq '$($sam.Replace("'","''"))'" -ErrorAction Stop){
            $results.Add([pscustomobject]@{SamAccountName=$sam;Status='Skipped';Details='Account already exists.'});continue
        }
        $resolvedGroups=@()
        foreach($group in $groups){$resolvedGroups+=Get-ADGroup -Identity $group -ErrorAction Stop}
        if(-not $InitialPassword){
            $InitialPassword=Read-Host 'Enter the initial password for new accounts (input is secure)' -AsSecureString
            if(-not $InitialPassword -or $InitialPassword.Length -eq 0){throw 'A non-empty initial password is required.'}
        }
        $newParams=@{SamAccountName=$sam;Name=$display;GivenName=$u.GivenName;Surname=$u.Surname;DisplayName=$display;UserPrincipalName=$upn;Path=$dnOU;Enabled=$false;AccountPassword=$InitialPassword;ErrorAction='Stop'}
        if($u.Title){$newParams.Title=$u.Title};if($u.Department){$newParams.Department=$u.Department}
        New-ADUser @newParams
        $groupErrors=[System.Collections.Generic.List[string]]::new()
        foreach($group in $resolvedGroups){
            try{Add-ADGroupMember -Identity $group -Members $sam -ErrorAction Stop}
            catch{$groupErrors.Add("$($group.Name): $($_.Exception.Message)")}
        }
        if($groupErrors.Count){
            $results.Add([pscustomobject]@{SamAccountName=$sam;Status='CreatedDisabled_GroupAssignmentFailed';Details=($groupErrors -join ' | ')})
            continue
        }
        if($EnableAccounts){
            try {
                Enable-ADAccount -Identity $sam -ErrorAction Stop
                $results.Add([pscustomobject]@{SamAccountName=$sam;Status='CreatedAndEnabled';Details='Account created and all requested group memberships applied.'})
            } catch {
                $results.Add([pscustomobject]@{SamAccountName=$sam;Status='CreatedDisabled_EnableFailed';Details=$_.Exception.Message})
                Write-Log -Level ERROR -Message "Account $($sam) was created and remains disabled because enabling failed: $($_.Exception.Message)" -ScriptName $scriptName
            }
        } else {
            $results.Add([pscustomobject]@{SamAccountName=$sam;Status='CreatedDisabled';Details='All requested group memberships applied.'})
        }
    }catch{
        $results.Add([pscustomobject]@{SamAccountName=$sam;Status='FailedBeforeCreationOrPartial';Details=$_.Exception.Message})
        Write-Log -Level ERROR -Message "Failed to provision $($sam): $($_.Exception.Message)" -ScriptName $scriptName
    }
}
$results

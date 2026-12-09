<#
.SYNOPSIS
    Move AD objects to OUs based on attribute rules.
.DESCRIPTION
    Rules CSV columns: Attribute,Value,TargetOU. Use -TestOnly or -WhatIf to preview.
    Requires the ActiveDirectory module and appropriate move permissions.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [string]$RulesCsv,
    [switch]$TestOnly,
    [ValidateNotNullOrEmpty()][string]$Filter='(objectClass=user)'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module ActiveDirectory -ErrorAction Stop
$modulePath=Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if(Test-Path $modulePath){Import-Module $modulePath -Force}
$scriptName='OU-AutoMove'
$rules=if($RulesCsv){@(Import-Csv -Path $RulesCsv -ErrorAction Stop)}else{@(
    [pscustomobject]@{Attribute='Department';Value='HR';TargetOU='OU=HR,DC=contoso,DC=com'},
    [pscustomobject]@{Attribute='Office';Value='Vancouver';TargetOU='OU=Vancouver,DC=contoso,DC=com'}
)}
if(-not $rules.Count){throw 'No OU mapping rules were supplied.'}
foreach($column in 'Attribute','Value','TargetOU'){
    if($column -notin $rules[0].PSObject.Properties.Name){throw "Rules CSV is missing required column '$column'."}
}
$objects=Get-ADObject -LDAPFilter $Filter -Properties * -ErrorAction Stop
foreach($object in $objects){
    foreach($rule in $rules){
        if([string]::IsNullOrWhiteSpace([string]$rule.Attribute) -or [string]::IsNullOrWhiteSpace([string]$rule.TargetOU)){continue}
        $value=$object.($rule.Attribute)
        if($null -ne $value -and $value -eq $rule.Value){
            $action="Move object to $($rule.TargetOU) because $($rule.Attribute) equals '$($rule.Value)'"
            if($TestOnly){Write-Log -Message "TestOnly: $action; object=$($object.DistinguishedName)" -Level INFO -ScriptName $scriptName;continue}
            if($PSCmdlet.ShouldProcess($object.DistinguishedName,$action)){
                try{Move-ADObject -Identity $object.DistinguishedName -TargetPath $rule.TargetOU -ErrorAction Stop;Write-Log -Message "Moved $($object.DistinguishedName) to $($rule.TargetOU)." -Level INFO -ScriptName $scriptName}
                catch{Write-ErrorLog -Message "Failed to move $($object.DistinguishedName): $_" -ScriptName $scriptName}
            }
        }
    }
}
Write-Log -Message "Completed $scriptName." -Level INFO -ScriptName $scriptName

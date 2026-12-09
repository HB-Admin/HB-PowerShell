<#
.SYNOPSIS
    Move AD user objects to OUs based on explicit attribute rules.
.DESCRIPTION
    Rules CSV columns: Attribute,Value,TargetOU. The first matching rule wins.
    SearchBase is mandatory so moves are limited to an explicitly approved OU.
    Use -TestOnly or -WhatIf to preview. No example domain or target OU is assumed.
    Requires the ActiveDirectory module and appropriate move permissions.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateScript({Test-Path -LiteralPath $_ -PathType Leaf})][string]$RulesCsv,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SearchBase,
    [switch]$TestOnly,
    [ValidateNotNullOrEmpty()][string]$Filter='(&(objectCategory=person)(objectClass=user))'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module ActiveDirectory -ErrorAction Stop
$modulePath=Join-Path $PSScriptRoot '..\Modules\Logging-Utility\Logging-Utility.psm1'
if(Test-Path $modulePath){Import-Module $modulePath -Force -ErrorAction Stop}
$scriptName='OU-AutoMove'
Get-ADOrganizationalUnit -Identity $SearchBase -ErrorAction Stop | Out-Null
$rules=@(Import-Csv -LiteralPath $RulesCsv -ErrorAction Stop)
if(-not $rules.Count){throw 'Rules CSV contains no mapping rules.'}
foreach($column in 'Attribute','Value','TargetOU'){
    if($column -notin $rules[0].PSObject.Properties.Name){throw "Rules CSV is missing required column '$column'."}
}
$allowedAttributes=@('department','title','description','company','city','state','postalCode','physicalDeliveryOfficeName') + @(1..15 | ForEach-Object {"extensionAttribute$_"})
foreach($rule in $rules){
    $attribute=([string]$rule.Attribute).Trim()
    $target=([string]$rule.TargetOU).Trim()
    if([string]::IsNullOrWhiteSpace($attribute) -or [string]::IsNullOrWhiteSpace([string]$rule.Value) -or [string]::IsNullOrWhiteSpace($target)){
        throw 'Every mapping row must contain a non-empty Attribute, Value, and TargetOU.'
    }
    if($attribute -notin $allowedAttributes){throw "Attribute '$attribute' is not in the supported allow-list."}
    Get-ADOrganizationalUnit -Identity $target -ErrorAction Stop | Out-Null
}
$properties=@('DistinguishedName') + @($rules.Attribute | ForEach-Object {([string]$_).Trim()} | Select-Object -Unique)
$objects=Get-ADUser -LDAPFilter $Filter -SearchBase $SearchBase -Properties $properties -ErrorAction Stop
foreach($object in $objects){
    foreach($rule in $rules){
        $attribute=([string]$rule.Attribute).Trim()
        $value=$object.$attribute
        if($null -ne $value -and [string]$value -eq [string]$rule.Value){
            $target=([string]$rule.TargetOU).Trim()
            $action="Move object to $target because $attribute equals '$($rule.Value)'"
            if($TestOnly){Write-Log -Message "TestOnly: $action; object=$($object.DistinguishedName)" -Level INFO -ScriptName $scriptName}
            elseif($PSCmdlet.ShouldProcess($object.DistinguishedName,$action)){
                Move-ADObject -Identity $object.DistinguishedName -TargetPath $target -ErrorAction Stop
                Write-Log -Message "Moved $($object.DistinguishedName) to $target." -Level INFO -ScriptName $scriptName
            }
            break
        }
    }
}
Write-Log -Message "Completed $scriptName." -Level INFO -ScriptName $scriptName

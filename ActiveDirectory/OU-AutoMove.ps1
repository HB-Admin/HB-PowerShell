<#
.SYNOPSIS
    Move AD objects to OUs based on attribute rules.

.DESCRIPTION
    This script reads rules (hard-coded or CSV) that map attribute values to target OUs.
    For example, move users with Department "HR" to "OU=HR,DC=contoso,DC=com".

    Requires: ActiveDirectory module

.PARAMETER RulesCsv
    Optional CSV that defines mapping rules. CSV schema:
    Attribute,Value,TargetOU
    e.g. Department,HR,"OU=HR,DC=contoso,DC=com"

.PARAMETER TestOnly
    If specified, performs no moves; logs planned moves only.

.PARAMETER Filter
    Optional LDAP filter for objects to evaluate (default: user objects).

.EXAMPLE
    .\OU-AutoMove.ps1 -RulesCsv .\ou-rules.csv -TestOnly

.NOTES
    Author  : Harman Badesha (HB-Admin)
    Created : 2025-02-20
    Version : 1.0
#>

[CmdletBinding()]
param(
    [string] $RulesCsv,
    [switch] $TestOnly,
    [string] $Filter = "(objectClass=user)"
)

Import-Module ActiveDirectory -ErrorAction Stop
$modulePath = Join-Path $PSScriptRoot '..\modules\Logging-Utility\Logging-Utility.psm1'
if (Test-Path $modulePath) { Import-Module $modulePath -Force }

$scriptName = 'OU-AutoMove'
Write-Log -Message "Starting $scriptName (TestOnly=$TestOnly)" -Level INFO -ScriptName $scriptName

# Load rules
$rules = @()
if ($RulesCsv) {
    try {
        $rules = Import-Csv -Path $RulesCsv
    } catch {
        Write-ErrorLog -Message "Failed to load rules CSV ${RulesCsv}: $_" -ScriptName $scriptName
        throw
    }
} else {
    # Example default rules - edit as needed
    $rules += [PSCustomObject]@{ Attribute="Department"; Value="HR"; TargetOU="OU=HR,DC=contoso,DC=com" }
    $rules += [PSCustomObject]@{ Attribute="Office"; Value="Vancouver"; TargetOU="OU=Vancouver,DC=contoso,DC=com" }
}

# Find objects
$objects = Get-ADObject -LDAPFilter $Filter -Properties * -ErrorAction Stop

foreach ($obj in $objects) {
    foreach ($r in $rules) {
        $attr = $r.Attribute
        $val = $r.Value
        $target = $r.TargetOU

        $objVal = $obj.$attr
        if ($null -ne $objVal -and ($objVal -eq $val)) {
            Write-Log -Message "Object $($obj.DistinguishedName) matches rule $attr=$val -> $target" -Level INFO -ScriptName $scriptName
            if (-not $TestOnly) {
                try {
                    Move-ADObject -Identity $obj.DistinguishedName -TargetPath $target -ErrorAction Stop
                    Write-Log -Message "Moved $($obj.DistinguishedName) to $target" -Level INFO -ScriptName $scriptName
                } catch {
                    Write-ErrorLog -Message "Failed to move $($obj.DistinguishedName): $_" -ScriptName $scriptName
                }
            } else {
                Write-Log -Message "TestOnly: would move $($obj.DistinguishedName) to $target" -Level INFO -ScriptName $scriptName
            }
        }
    }
}

Write-Log -Message "Completed $scriptName" -Level INFO -ScriptName $scriptName

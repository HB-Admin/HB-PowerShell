<#
.SYNOPSIS
    Export enabled Windows Defender Firewall rules and associated filters.
.DESCRIPTION
    Read-only local audit of enabled firewall rules, profiles, addresses, ports,
    protocols, direction, action, and application/service filters.
.PARAMETER OutputPath
    Optional CSV destination.
.EXAMPLE
    .\FirewallRule-Audit.ps1 -OutputPath .\Reports\FirewallRules.csv
#>
[CmdletBinding()]
param([string]$OutputPath=(Join-Path $PSScriptRoot "..\Reports\FirewallRules-$env:COMPUTERNAME-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv'))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    $rules=Get-NetFirewallRule -PolicyStore ActiveStore -Enabled True
    $report=foreach($rule in $rules){
        $port=Get-NetFirewallPortFilter -AssociatedNetFirewallRule $rule
        $address=Get-NetFirewallAddressFilter -AssociatedNetFirewallRule $rule
        $app=Get-NetFirewallApplicationFilter -AssociatedNetFirewallRule $rule
        $service=Get-NetFirewallServiceFilter -AssociatedNetFirewallRule $rule
        [pscustomobject]@{
            ComputerName=$env:COMPUTERNAME;DisplayName=$rule.DisplayName;Name=$rule.Name
            Enabled=$rule.Enabled;Profile=($rule.Profile -join ',');Direction=$rule.Direction
            Action=$rule.Action;Protocol=($port.Protocol -join ',')
            LocalPort=($port.LocalPort -join ',');RemotePort=($port.RemotePort -join ',')
            LocalAddress=($address.LocalAddress -join ',');RemoteAddress=($address.RemoteAddress -join ',')
            Program=$app.Program;Service=$service.Service;PolicyStoreSource=$rule.PolicyStoreSource
            PolicyStoreSourceType=$rule.PolicyStoreSourceType
        }
    }
    $dir=Split-Path -Parent $OutputPath
    if($dir -and -not(Test-Path $dir)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    $report|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    $report
}catch{Write-Error "Firewall audit failed: $($_.Exception.Message)";throw}

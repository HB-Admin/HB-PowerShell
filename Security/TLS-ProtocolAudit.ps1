<#
.SYNOPSIS
    Audit Schannel TLS protocol registry configuration.
.DESCRIPTION
    Reads client and server protocol Enabled/DisabledByDefault values for TLS 1.0,
    1.1, 1.2 and 1.3. Missing registry values are reported as NotConfigured,
    not interpreted as proof that a protocol is enabled or disabled.
.PARAMETER OutputPath
    Optional CSV report destination.
.EXAMPLE
    .\TLS-ProtocolAudit.ps1 -OutputPath .\Reports\TLS-Audit.csv
#>
[CmdletBinding()]
param([string]$OutputPath=(Join-Path $PSScriptRoot "..\Reports\TLS-Audit-$env:COMPUTERNAME-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv"))
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$protocols='TLS 1.0','TLS 1.1','TLS 1.2','TLS 1.3'
$roles='Client','Server'
$base='HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols'
$report=foreach($protocol in $protocols){
    foreach($role in $roles){
        $key=Join-Path (Join-Path $base $protocol) $role
        $values=$null
        if(Test-Path $key){$values=Get-ItemProperty -Path $key}
        [pscustomobject]@{
            ComputerName=$env:COMPUTERNAME;Protocol=$protocol;Role=$role
            Enabled=if($null -ne $values -and $values.PSObject.Properties.Name -contains 'Enabled'){$values.Enabled}else{'NotConfigured'}
            DisabledByDefault=if($null -ne $values -and $values.PSObject.Properties.Name -contains 'DisabledByDefault'){$values.DisabledByDefault}else{'NotConfigured'}
            RegistryPath=$key
            Note='Registry configuration only; effective protocol support also depends on OS, .NET and application settings.'
        }
    }
}
$dir=Split-Path -Parent $OutputPath
if($dir -and -not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop|Out-Null}
$report|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
$report

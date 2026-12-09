<#
.SYNOPSIS
    Report Microsoft Defender Antivirus health on local or remote computers.
.DESCRIPTION
    Collects Defender preference and status data. Remote collection requires
    PowerShell remoting and appropriate permissions.
.PARAMETER ComputerName
    Target computer names. Defaults to the local computer.
.PARAMETER OutputPath
    Optional CSV report path.
.EXAMPLE
    .\Defender-AVStatus.ps1 -ComputerName PC001,PC002 -OutputPath .\Reports\Defender.csv
#>
[CmdletBinding()]
param(
    [string[]]$ComputerName=$env:COMPUTERNAME,
    [string]$OutputPath
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$results=foreach($computer in $ComputerName){
    try {
        $data=Invoke-Command -ComputerName $computer -ErrorAction Stop -ScriptBlock {
            $status=Get-MpComputerStatus -ErrorAction Stop
            [pscustomobject]@{
                ComputerName=$env:COMPUTERNAME
                AntivirusEnabled=$status.AntivirusEnabled
                RealTimeProtectionEnabled=$status.RealTimeProtectionEnabled
                BehaviorMonitorEnabled=$status.BehaviorMonitorEnabled
                IoavProtectionEnabled=$status.IoavProtectionEnabled
                OnAccessProtectionEnabled=$status.OnAccessProtectionEnabled
                AntivirusSignatureVersion=$status.AntivirusSignatureVersion
                AntivirusSignatureLastUpdated=$status.AntivirusSignatureLastUpdated
                QuickScanAge=$status.QuickScanAge
                FullScanAge=$status.FullScanAge
                RebootRequired=$status.RebootRequired
                CheckedAt=Get-Date
            }
        }
        $data
    } catch {
        [pscustomobject]@{ComputerName=$computer;Error=$_.Exception.Message;CheckedAt=Get-Date}
    }
}
if($OutputPath){
    $dir=Split-Path -Parent $OutputPath
    if(-not(Test-Path $dir)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    $results|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
}
$results

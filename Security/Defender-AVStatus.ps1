<#
.SYNOPSIS
    Report Microsoft Defender Antivirus health on local or remote computers.
.DESCRIPTION
    Collects Defender status data locally without requiring WinRM, or remotely through
    PowerShell remoting. Remote collection requires WinRM and suitable permissions.
.PARAMETER ComputerName
    Target computer names. Defaults to the local computer.
.PARAMETER OutputPath
    Optional CSV report path.
#>
[CmdletBinding()]
param([string[]]$ComputerName=$env:COMPUTERNAME,[string]$OutputPath)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$results=foreach($computer in $ComputerName){
    try{
        if($computer -in @('.','localhost',$env:COMPUTERNAME)){
            $status=Get-MpComputerStatus -ErrorAction Stop
            [pscustomobject]@{
                ComputerName=$env:COMPUTERNAME;AntivirusEnabled=$status.AntivirusEnabled
                RealTimeProtectionEnabled=$status.RealTimeProtectionEnabled;BehaviorMonitorEnabled=$status.BehaviorMonitorEnabled
                IoavProtectionEnabled=$status.IoavProtectionEnabled;OnAccessProtectionEnabled=$status.OnAccessProtectionEnabled
                AntivirusSignatureVersion=$status.AntivirusSignatureVersion;AntivirusSignatureLastUpdated=$status.AntivirusSignatureLastUpdated
                QuickScanAge=$status.QuickScanAge;FullScanAge=$status.FullScanAge;RebootRequired=$status.RebootRequired;CheckedAt=Get-Date;Error=$null
            }
        }else{
            Invoke-Command -ComputerName $computer -ErrorAction Stop -ScriptBlock {
                $status=Get-MpComputerStatus -ErrorAction Stop
                [pscustomobject]@{
                    ComputerName=$env:COMPUTERNAME;AntivirusEnabled=$status.AntivirusEnabled
                    RealTimeProtectionEnabled=$status.RealTimeProtectionEnabled;BehaviorMonitorEnabled=$status.BehaviorMonitorEnabled
                    IoavProtectionEnabled=$status.IoavProtectionEnabled;OnAccessProtectionEnabled=$status.OnAccessProtectionEnabled
                    AntivirusSignatureVersion=$status.AntivirusSignatureVersion;AntivirusSignatureLastUpdated=$status.AntivirusSignatureLastUpdated
                    QuickScanAge=$status.QuickScanAge;FullScanAge=$status.FullScanAge;RebootRequired=$status.RebootRequired;CheckedAt=Get-Date;Error=$null
                }
            }
        }
    }catch{
        [pscustomobject]@{ComputerName=$computer;AntivirusEnabled=$null;RealTimeProtectionEnabled=$null;BehaviorMonitorEnabled=$null;IoavProtectionEnabled=$null;OnAccessProtectionEnabled=$null;AntivirusSignatureVersion=$null;AntivirusSignatureLastUpdated=$null;QuickScanAge=$null;FullScanAge=$null;RebootRequired=$null;CheckedAt=Get-Date;Error=$_.Exception.Message}
    }
}
if($OutputPath){
    $directory=Split-Path -Parent $OutputPath
    if($directory -and -not(Test-Path $directory)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
    $results|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
}
$results

<#
.SYNOPSIS
    Example Intune Remediations detection script for a required Windows service.
.DESCRIPTION
    Configure the service name and desired startup state below. Detection scripts
    should exit 0 when compliant and exit 1 when remediation is required. Keep detection
    and remediation scripts separate when uploading a remediation package to Intune.
.NOTES
    This file is the detection-side example. Pair it with a remediation script that
    performs the required change. Test on a pilot device before broad deployment.
#>
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$serviceName='wuauserv' # TODO: Set the service to monitor.
$desiredStartupType='Manual' # Win32_Service.StartMode values: Auto, Manual, Disabled.
try{
    $service=Get-CimInstance -ClassName Win32_Service -Filter "Name='$serviceName'" -ErrorAction Stop
    if(-not $service){Write-Output "Non-compliant: service '$serviceName' was not found.";exit 1}
    $startupMatches=$service.StartMode -eq $desiredStartupType
    $runningMatches=if($desiredStartupType -eq 'Disabled'){$service.State -ne 'Running'}else{$true}
    if($startupMatches -and $runningMatches){Write-Output "Compliant: $serviceName startup mode is $desiredStartupType.";exit 0}
    Write-Output "Non-compliant: $serviceName startup=$($service.StartMode), state=$($service.State); expected startup=$desiredStartupType."
    exit 1
}catch{Write-Output "Detection failed: $($_.Exception.Message)";exit 1}

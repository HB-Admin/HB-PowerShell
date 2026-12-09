<#
.SYNOPSIS
    Perform local server maintenance with preview and confirmation support.
.DESCRIPTION
    Reports disk usage, clears selected temporary/cache directories, and can optionally
    clear event logs or reboot. Use -WhatIf to preview destructive actions.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param([switch]$ClearEventLogs,[switch]$RebootWhenDone)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$basePath='C:\HB-Automation'
$logPath=Join-Path $basePath 'Logs'
New-Item -ItemType Directory -Path $logPath -Force -ErrorAction Stop|Out-Null
$logFile=Join-Path $logPath ('Maintenance-{0}.log' -f (Get-Date -Format 'yyyy-MM-dd_HH-mm'))
function Write-HBLog {
    param([string]$Message)
    $line="$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - $Message"
    Add-Content -LiteralPath $logFile -Value $line -ErrorAction Stop
    Write-Information -MessageData $line -InformationAction Continue
}
Write-HBLog '===== HB Server Maintenance Started ====='
foreach($drive in (Get-PSDrive -PSProvider FileSystem|Where-Object{$_.Used -gt 0})){
    $total=$drive.Used+$drive.Free
    if($total -gt 0){
        $percent=[math]::Round(($drive.Used/$total)*100,2)
        Write-HBLog ("Drive {0}: used {1} GB / {2} GB ({3}%)" -f $drive.Name,[math]::Round($drive.Used/1GB,2),[math]::Round($total/1GB,2),$percent)
    }
}
$tempPaths=@($env:TEMP,'C:\Windows\Temp','C:\ProgramData\Microsoft\Windows\WER\ReportQueue')
foreach($path in $tempPaths){
    if($path -and (Test-Path -LiteralPath $path -PathType Container)){
        foreach($item in (Get-ChildItem -LiteralPath $path -Force -ErrorAction Stop)){
            if($PSCmdlet.ShouldProcess($item.FullName,'Remove temporary item')){
                Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
            }
        }
    }
}
$updateCache='C:\Windows\SoftwareDistribution\Download'
if((Test-Path -LiteralPath $updateCache -PathType Container) -and $PSCmdlet.ShouldProcess($updateCache,'Clear Windows Update download cache')){
    $stopped=@()
    try {
        foreach($serviceName in 'wuauserv','bits'){
            $service=Get-Service -Name $serviceName -ErrorAction SilentlyContinue
            if($service -and $service.Status -eq 'Running'){
                Stop-Service -Name $serviceName -Force -ErrorAction Stop
                $stopped+=$serviceName
            }
        }
        Get-ChildItem -LiteralPath $updateCache -Force -ErrorAction Stop |
            Remove-Item -Recurse -Force -ErrorAction Stop
    } finally {
        foreach($serviceName in $stopped){
            try { Start-Service -Name $serviceName -ErrorAction Stop }
            catch { Write-Warning "Could not restart service '$serviceName': $($_.Exception.Message)" }
        }
    }
}
if($ClearEventLogs){
    foreach($eventLog in (wevtutil.exe el)){
        if($PSCmdlet.ShouldProcess($eventLog,'Clear Windows Event Log')){
            & wevtutil.exe cl $eventLog
            if($LASTEXITCODE -ne 0){throw "Failed to clear event log '$eventLog' (exit code $LASTEXITCODE)."}
            Write-HBLog "Cleared event log: $eventLog"
        }
    }
}
if($RebootWhenDone -and $PSCmdlet.ShouldProcess($env:COMPUTERNAME,'Schedule reboot in 60 seconds')){
    & shutdown.exe /r /t 60 /c 'HB-Automation scheduled maintenance reboot'
    if($LASTEXITCODE -ne 0){throw "Failed to schedule reboot (exit code $LASTEXITCODE)."}
}
Write-HBLog '===== HB Server Maintenance Complete ====='
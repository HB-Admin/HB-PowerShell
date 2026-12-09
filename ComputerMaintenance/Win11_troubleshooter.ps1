<#
.SYNOPSIS
    Perform selected Windows 11 upgrade troubleshooting and repair steps.
.DESCRIPTION
    Resets Windows Update components, runs DISM/SFC, and optionally repairs the
    ConfigMgr client. This makes system-wide changes; use -WhatIf to preview.
    Run elevated and review the impact before execution.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$LogFile=Join-Path $env:windir ("Windows11_Upgrade_Troubleshooting_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-HBLog {
    param([string]$Message)
    $line="{0} : {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message
    Add-Content -LiteralPath $LogFile -Value $line -ErrorAction Stop
    Write-Output $line
}
Write-HBLog 'Starting Windows 11 upgrade troubleshooting.'
$upgradePath=Join-Path $env:SystemDrive '$WINDOWS.~BT'
if(Test-Path -LiteralPath $upgradePath){
    if($PSCmdlet.ShouldProcess($upgradePath,'Grant SYSTEM full control recursively')){
        & icacls.exe $upgradePath /grant 'SYSTEM:(OI)(CI)F' /T | Out-Null
        if($LASTEXITCODE -ne 0){throw "icacls failed with exit code $LASTEXITCODE."}
        Write-HBLog "Updated SYSTEM permissions on $upgradePath."
    }
}else{Write-HBLog "Upgrade folder not found: $upgradePath"}

if($PSCmdlet.ShouldProcess('Windows Update services and cache','Stop services, rename update caches, and restart previously running services')){
    $serviceNames='wuauserv','cryptSvc','bits','msiserver'
    $runningServices=@()
    try {
        foreach($serviceName in $serviceNames){
            $service=Get-Service -Name $serviceName -ErrorAction SilentlyContinue
            if($service -and $service.Status -eq 'Running'){
                Stop-Service -Name $serviceName -Force -ErrorAction Stop
                $runningServices+=$serviceName
            }
        }
        foreach($item in @(
            @{Path=(Join-Path $env:windir 'SoftwareDistribution');NewName='SoftwareDistribution.HB-Old'},
            @{Path=(Join-Path $env:windir 'System32\catroot2');NewName='catroot2.HB-Old'}
        )){
            if(Test-Path -LiteralPath $item.Path){
                $target=Join-Path (Split-Path -Parent $item.Path) $item.NewName
                if(-not (Test-Path -LiteralPath $target)){
                    Rename-Item -LiteralPath $item.Path -NewName $item.NewName -ErrorAction Stop
                } else {
                    Write-Warning "Skipped rename because backup already exists: $target"
                }
            }
        }
        Write-HBLog 'Windows Update component cache reset completed.'
    } finally {
        foreach($serviceName in $runningServices){
            try { Start-Service -Name $serviceName -ErrorAction Stop }
            catch { Write-Warning "Could not restart service '$serviceName': $($_.Exception.Message)" }
        }
    }
}
if($PSCmdlet.ShouldProcess('Windows component store','Run DISM health checks and RestoreHealth')){
    foreach($argument in @('/CheckHealth','/ScanHealth','/RestoreHealth')){
        & dism.exe /Online /Cleanup-Image $argument
        if($LASTEXITCODE -ne 0){throw "DISM $argument failed with exit code $LASTEXITCODE."}
    }
    Write-HBLog 'DISM completed successfully.'
}
if($PSCmdlet.ShouldProcess('Windows system files','Run SFC /scannow')){
    & sfc.exe /scannow
    if($LASTEXITCODE -notin 0,1){throw "SFC failed with exit code $LASTEXITCODE."}
    Write-HBLog "SFC completed with exit code $LASTEXITCODE."
}
$clientSetup=Join-Path $env:windir 'ccmsetup\ccmsetup.exe'
if(Test-Path -LiteralPath $clientSetup){
    if($PSCmdlet.ShouldProcess('Configuration Manager client','Run ccmsetup.exe /repair')){
        $process=Start-Process -FilePath $clientSetup -ArgumentList '/repair' -Wait -PassThru -NoNewWindow -ErrorAction Stop
        if($process.ExitCode -ne 0){throw "ConfigMgr client repair failed with exit code $($process.ExitCode)."}
        Write-HBLog 'ConfigMgr client repair completed successfully.'
    }
}else{Write-HBLog 'ConfigMgr client setup executable not found; skipping client repair.'}
Write-HBLog 'Troubleshooting run completed.'
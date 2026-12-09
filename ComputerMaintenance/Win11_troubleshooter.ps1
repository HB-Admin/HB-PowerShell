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
$LogFile='C:\Windows11_Upgrade_Troubleshooting.log'
function Write-Log {
    param([string]$Message)
    $line="{0} : {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message
    Write-Output $line | Tee-Object -FilePath $LogFile -Append
}
Write-Log 'Starting Windows 11 upgrade troubleshooting.'
$upgradePath='C:\$WINDOWS.~BT'
if(Test-Path -LiteralPath $upgradePath){
    if($PSCmdlet.ShouldProcess($upgradePath,'Grant SYSTEM full control recursively')){
        & icacls.exe $upgradePath /grant 'SYSTEM:(OI)(CI)F' /T | Out-Null
        if($LASTEXITCODE -ne 0){Write-Warning "icacls returned exit code $LASTEXITCODE."}
        else{Write-Log "Updated SYSTEM permissions on $upgradePath."}
    }
}else{Write-Log "Upgrade folder not found: $upgradePath"}
$serviceNames='wuauserv','cryptSvc','bits','msiserver'
if($PSCmdlet.ShouldProcess('Windows Update services and cache','Stop services, rename update caches, and restart services')){
    foreach($service in $serviceNames){Stop-Service -Name $service -Force -ErrorAction SilentlyContinue}
    foreach($item in @(
        @{Path='C:\Windows\SoftwareDistribution';NewName='SoftwareDistribution.HB-Old'},
        @{Path='C:\Windows\System32\catroot2';NewName='catroot2.HB-Old'}
    )){
        if(Test-Path -LiteralPath $item.Path){
            $target=Join-Path (Split-Path -Parent $item.Path) $item.NewName
            if(-not (Test-Path -LiteralPath $target)){Rename-Item -LiteralPath $item.Path -NewName $item.NewName -ErrorAction Stop}
            else{Write-Warning "Skipped rename because backup already exists: $target"}
        }
    }
    foreach($service in $serviceNames){Start-Service -Name $service -ErrorAction SilentlyContinue}
    Write-Log 'Windows Update component reset completed.'
}
if($PSCmdlet.ShouldProcess('Windows component store','Run DISM health checks and RestoreHealth')){
    foreach($argument in @('/CheckHealth','/ScanHealth','/RestoreHealth')){
        & dism.exe /Online /Cleanup-Image $argument
        if($LASTEXITCODE -ne 0){throw "DISM $argument failed with exit code $LASTEXITCODE."}
    }
    Write-Log 'DISM completed successfully.'
}
if($PSCmdlet.ShouldProcess('Windows system files','Run SFC /scannow')){
    & sfc.exe /scannow
    if($LASTEXITCODE -notin 0,1){throw "SFC failed with exit code $LASTEXITCODE."}
    Write-Log "SFC completed with exit code $LASTEXITCODE."
}
$clientSetup='C:\Windows\ccmsetup\ccmsetup.exe'
if(Test-Path -LiteralPath $clientSetup){
    if($PSCmdlet.ShouldProcess('Configuration Manager client','Run ccmsetup.exe /repair')){
        $process=Start-Process -FilePath $clientSetup -ArgumentList '/repair' -Wait -PassThru -NoNewWindow
        if($process.ExitCode -ne 0){throw "ConfigMgr client repair failed with exit code $($process.ExitCode)."}
        Write-Log 'ConfigMgr client repair completed successfully.'
    }
}else{Write-Log 'ConfigMgr client setup executable not found; skipping client repair.'}
Write-Log 'Troubleshooting run completed.'

<#
.SYNOPSIS
    Perform a read-only Windows Update health check.
.DESCRIPTION
    Checks the Windows Update service, last successful installation timestamp,
    and pending updates. -DryRun performs checks but does not create report files.
.PARAMETER DryRun
    Run checks without writing a report.
#>
[CmdletBinding()]
param([switch]$DryRun)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$OutputFolder='C:\Reports'
if(-not $DryRun -and -not(Test-Path -LiteralPath $OutputFolder -PathType Container)){
    New-Item -Path $OutputFolder -ItemType Directory -Force -ErrorAction Stop|Out-Null
}
$ReportFile=Join-Path $OutputFolder ("WindowsUpdate_Health_{0}.txt" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-HBLog{
    param([string]$Message)
    $line="{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message
    Write-Information -MessageData $line -InformationAction Continue
    if(-not $DryRun){Add-Content -LiteralPath $ReportFile -Value $line -ErrorAction Stop}
}
Write-HBLog "INFO: Starting Windows Update health check on $env:COMPUTERNAME"
try{
    $wuService=Get-Service -Name wuauserv -ErrorAction Stop
    Write-HBLog "INFO: Windows Update service status: $($wuService.Status)"
    try{
        $lastScan=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\Results\Install' -Name LastSuccessTime -ErrorAction Stop).LastSuccessTime
        Write-HBLog "INFO: Last successful update installation: $lastScan"
    }catch{Write-HBLog "WARN: Could not determine last successful update installation: $($_.Exception.Message)"}
    $updateSession=New-Object -ComObject Microsoft.Update.Session
    $updateSearcher=$updateSession.CreateUpdateSearcher()
    $pending=$updateSearcher.Search('IsInstalled=0').Updates
    Write-HBLog "INFO: Pending updates count: $($pending.Count)"
    foreach($update in $pending){
        $kbid=$update.KBArticleIDs -join ', '
        Write-HBLog "Pending - $($update.Title) (KB: $kbid)"
    }
    if($DryRun){Write-HBLog 'INFO: DryRun complete; no report file was written.'}
    else{Write-HBLog "INFO: Health check report saved to $ReportFile"}
}catch{
    Write-HBLog "ERROR: Health check failed - $($_.Exception.Message)"
    throw
}

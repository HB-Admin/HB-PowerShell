<#
.SYNOPSIS
    Generate a Windows Update inventory report for the local machine.
.DESCRIPTION
    Lists installed and pending updates using the Windows Update Agent COM API.
    Requires Windows PowerShell on Windows and access to the Windows Update service.
#>
[CmdletBinding()]
param([string]$OutputFolder='C:\Reports')
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(-not(Test-Path -LiteralPath $OutputFolder -PathType Container)){
    New-Item -Path $OutputFolder -ItemType Directory -Force -ErrorAction Stop|Out-Null
}
$ReportFile=Join-Path $OutputFolder ("WindowsUpdate_Report_{0}.txt" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-HBLog{
    param([string]$Message)
    $line="{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message
    Write-Information -MessageData $line -InformationAction Continue
    Add-Content -LiteralPath $ReportFile -Value $line -ErrorAction Stop
}
Write-HBLog "INFO: Starting Windows Update report on $env:COMPUTERNAME"
try{
    $updateSession=New-Object -ComObject Microsoft.Update.Session
    $updateSearcher=$updateSession.CreateUpdateSearcher()
    $searchResult=$updateSearcher.Search('IsInstalled=0 or IsInstalled=1')
    Write-HBLog "INFO: Total updates found: $($searchResult.Updates.Count)"
    foreach($update in $searchResult.Updates){
        $status=if($update.IsInstalled){'Installed'}else{'Pending'}
        $kbid=$update.KBArticleIDs -join ', '
        Write-HBLog "$status - $($update.Title) (KB: $kbid)"
    }
    Write-HBLog "INFO: Report saved to $ReportFile"
}catch{
    Write-HBLog "ERROR: Failed to generate report - $($_.Exception.Message)"
    throw
}

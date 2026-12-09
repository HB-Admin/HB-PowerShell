<#
.SYNOPSIS
    Schedule and run ConfigMgr Content Library Cleanup for one distribution point.
.DESCRIPTION
    Defaults to the tool's non-destructive scan. Use -Delete to enable deletion.
    Requires ContentLibraryCleanup.exe, ConfigMgr Full Administrator permissions, and
    the FQDN of the target distribution point. Secondary-site DPs also require the
    parent primary site FQDN and site code.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$DistributionPoint,
    [Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$CleanupExePath,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$LogPath,
    [string]$PrimarySiteServer,
    [ValidatePattern('^[A-Za-z0-9]{3}$')][string]$SiteCode,
    [ValidateSet('SYSTEM','LOCAL SERVICE','NETWORK SERVICE')][string]$TaskUser='SYSTEM',
    [string]$TaskName='ConfigMgr Content Library Cleanup',
    [switch]$Delete
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(($PrimarySiteServer -and -not $SiteCode) -or ($SiteCode -and -not $PrimarySiteServer)){throw 'Specify both PrimarySiteServer and SiteCode for a secondary-site distribution point.'}
New-Item -Path $LogPath -ItemType Directory -Force|Out-Null
$scriptLog=Join-Path $LogPath ("Automate-ContentLibraryCleanup_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-HBLog{param([string]$Message);Add-Content -LiteralPath $scriptLog -Value ("{0} | {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message)}
$arguments=@('/dp',('"{0}"' -f $DistributionPoint),'/log',('"{0}"' -f $LogPath),'/q')
if($PrimarySiteServer){$arguments+=@('/ps',('"{0}"' -f $PrimarySiteServer),'/sc',$SiteCode)}
if($Delete){$arguments+='/delete'}
$argumentLine=$arguments -join ' '
$taskPath='\Microsoft\Configuration Manager\'
$taskAction=New-ScheduledTaskAction -Execute $CleanupExePath -Argument $argumentLine
$taskTrigger=New-ScheduledTaskTrigger -Weekly -DaysOfWeek Saturday -At '00:00'
$taskPrincipal=New-ScheduledTaskPrincipal -UserId $TaskUser -LogonType ServiceAccount -RunLevel Highest
if($PSCmdlet.ShouldProcess("$taskPath$TaskName","Register weekly cleanup task for $DistributionPoint (Delete=$($Delete.IsPresent))")){
    if(Get-ScheduledTask -TaskName $TaskName -TaskPath $taskPath -ErrorAction SilentlyContinue){Unregister-ScheduledTask -TaskName $TaskName -TaskPath $taskPath -Confirm:$false -ErrorAction Stop}
    Register-ScheduledTask -Action $taskAction -Trigger $taskTrigger -Principal $taskPrincipal -TaskName $TaskName -TaskPath $taskPath -Force -ErrorAction Stop|Out-Null
    Write-HBLog "Registered weekly task '$TaskName' for $DistributionPoint. Delete=$($Delete.IsPresent)"
}
if($PSCmdlet.ShouldProcess($DistributionPoint,"Run ContentLibraryCleanup.exe (Delete=$($Delete.IsPresent))")){
    $process=Start-Process -FilePath $CleanupExePath -ArgumentList $argumentLine -Wait -PassThru -NoNewWindow
    if($process.ExitCode -ne 0){throw "ContentLibraryCleanup.exe failed with exit code $($process.ExitCode)."}
    Write-HBLog "Cleanup tool completed for $DistributionPoint with exit code 0. Delete=$($Delete.IsPresent)"
}
Write-Output "Configured and executed cleanup workflow for $DistributionPoint. Delete mode: $($Delete.IsPresent)."

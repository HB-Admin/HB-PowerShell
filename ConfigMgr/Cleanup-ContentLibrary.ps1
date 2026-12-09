<#
.SYNOPSIS
    Run ConfigMgr Content Library Cleanup against one distribution point.
.DESCRIPTION
    Defaults to the tool's non-destructive scan mode. Use -Delete to remove orphaned
    content. Review the tool log and start with a scan before deletion.
    Requires ContentLibraryCleanup.exe and ConfigMgr Full Administrator permissions.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$DistributionPoint,
    [Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$CleanupExePath,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$LogPath,
    [string]$PrimarySiteServer,
    [ValidatePattern('^[A-Za-z0-9]{3}$')][string]$SiteCode,
    [switch]$Delete
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(($PrimarySiteServer -and -not $SiteCode) -or ($SiteCode -and -not $PrimarySiteServer)){throw 'Specify both PrimarySiteServer and SiteCode for a secondary-site distribution point.'}
New-Item -Path $LogPath -ItemType Directory -Force|Out-Null
$arguments=@('/dp',('"{0}"' -f $DistributionPoint),'/log',('"{0}"' -f $LogPath),'/q')
if($PrimarySiteServer){$arguments+=@('/ps',('"{0}"' -f $PrimarySiteServer),'/sc',$SiteCode)}
if($Delete){$arguments+='/delete'}
$argumentLine=$arguments -join ' '
Write-Output "Running ContentLibraryCleanup for $DistributionPoint. Delete mode: $($Delete.IsPresent)."
$mode=if($Delete){'DELETE'}else{'SCAN'}
if($PSCmdlet.ShouldProcess($DistributionPoint,"Run ContentLibraryCleanup.exe in $mode mode")){
    $process=Start-Process -FilePath $CleanupExePath -ArgumentList $argumentLine -Wait -PassThru -NoNewWindow
    if($process.ExitCode -ne 0){throw "ContentLibraryCleanup.exe failed with exit code $($process.ExitCode)."}
    Write-Output "ContentLibraryCleanup completed successfully. Logs: $LogPath"
}

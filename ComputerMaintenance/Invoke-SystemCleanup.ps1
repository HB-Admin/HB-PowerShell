<#
.SYNOPSIS
    Clean selected Windows temporary/cache locations with preview support.
.DESCRIPTION
    Removes contents of known temporary and Windows Update download locations.
    Browser caches and inactive profile removal are opt-in. Profile deletion uses
    Win32_UserProfile metadata and skips loaded/special profiles; it never infers
    inactivity from a folder's LastWriteTime.
.PARAMETER Aggressive
    Also clear selected browser cache folders.
.PARAMETER DryRun
    Preview deletions without removing files.
.PARAMETER Reboot
    Reboot after cleanup (requires -Aggressive and explicit confirmation).
.PARAMETER DaysOld
    Minimum profile inactivity age for optional profile removal.
.PARAMETER RemoveInactiveProfiles
    Explicitly enable removal of old, unloaded, non-special local profiles.
#>
[CmdletBinding(SupportsShouldProcess=$true, ConfirmImpact='High')]
param(
    [switch]$Aggressive,
    [switch]$DryRun,
    [switch]$Reboot,
    [ValidateRange(1,3650)][int]$DaysOld=60,
    [switch]$RemoveInactiveProfiles
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$logFolder='C:\Scripts\Logs'
New-Item -Path $logFolder -ItemType Directory -Force -ErrorAction Stop | Out-Null
$logFile=Join-Path $logFolder ("SystemCleanup_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-Log {
    param([string]$Level,[string]$Message)
    $line="{0} [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Level,$Message
    Write-Host $line
    Add-Content -LiteralPath $logFile -Value $line
}
function Remove-Safely {
    param([Parameter(Mandatory)][string]$LiteralPath)
    if (-not (Test-Path -LiteralPath $LiteralPath)) { return }
    if ($DryRun) { Write-Log 'INFO' "DryRun: would remove $LiteralPath"; return }
    if ($PSCmdlet.ShouldProcess($LiteralPath,'Remove file or directory')) {
        Remove-Item -LiteralPath $LiteralPath -Recurse -Force -ErrorAction Stop
        Write-Log 'INFO' "Removed $LiteralPath"
    }
}
Write-Log 'INFO' "Starting cleanup. Aggressive=$Aggressive DryRun=$DryRun"
$paths=@($env:TEMP,'C:\Windows\Temp','C:\Windows\SoftwareDistribution\Download',
    'C:\ProgramData\Microsoft\Windows\WER\ReportQueue','C:\ProgramData\Microsoft\Windows\WER\ReportArchive',
    'C:\ProgramData\Microsoft\Windows\DeliveryOptimization\Cache')
foreach($path in $paths){
    if($path -and (Test-Path -LiteralPath $path -PathType Container)){
        Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue | ForEach-Object { Remove-Safely -LiteralPath $_.FullName }
    }
}
if($Aggressive){
    $profiles=Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object { -not $_.Special -and $_.LocalPath -like 'C:\Users\*' }
    foreach($profile in $profiles){
        $profilePath=$profile.LocalPath
        foreach($relative in @('AppData\Local\Google\Chrome\User Data\Default\Cache',
            'AppData\Local\Google\Chrome\User Data\Default\GPUCache',
            'AppData\Local\Microsoft\Edge\User Data\Default\Cache',
            'AppData\Local\Microsoft\Edge\User Data\Default\GPUCache')){
            $cache=Join-Path $profilePath $relative
            if(Test-Path -LiteralPath $cache -PathType Container){
                Get-ChildItem -LiteralPath $cache -Force -ErrorAction SilentlyContinue | ForEach-Object { Remove-Safely -LiteralPath $_.FullName }
            }
        }
    }
}
if($RemoveInactiveProfiles){
    $cutoff=(Get-Date).AddDays(-$DaysOld)
    $profiles=Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object {
        -not $_.Special -and -not $_.Loaded -and $_.LocalPath -like 'C:\Users\*' -and $_.LastUseTime -and $_.LastUseTime -lt $cutoff
    }
    foreach($profile in $profiles){
        $path=$profile.LocalPath
        if($DryRun){Write-Log 'INFO' "DryRun: would remove inactive profile $path (last use $($profile.LastUseTime))"}
        elseif($PSCmdlet.ShouldProcess($path,"Delete inactive Windows user profile last used $($profile.LastUseTime)")){
            Remove-CimInstance -InputObject $profile -ErrorAction Stop
            Write-Log 'INFO' "Removed inactive profile $path"
        }
    }
}
if($Reboot){
    if(-not $Aggressive){throw 'The -Reboot option requires -Aggressive.'}
    if($DryRun){Write-Log 'INFO' 'DryRun: would reboot.'}
    elseif($PSCmdlet.ShouldProcess($env:COMPUTERNAME,'Restart computer in 60 seconds')){
        shutdown.exe /r /t 60 /c 'System cleanup requested reboot by HB-Admin'
    }
}
Write-Log 'INFO' "Cleanup complete. Log: $logFile"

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
if($Reboot -and -not $Aggressive){throw 'The -Reboot option requires -Aggressive.'}
$logFolder='C:\Scripts\Logs'
New-Item -Path $logFolder -ItemType Directory -Force -ErrorAction Stop | Out-Null
$logFile=Join-Path $logFolder ("SystemCleanup_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-HBLog {
    param([string]$Level,[string]$Message)
    $line="{0} [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Level,$Message
    Write-Information -MessageData $line -InformationAction Continue
    Add-Content -LiteralPath $logFile -Value $line
}
function Remove-Safely {
    [CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
    param([Parameter(Mandatory)][string]$LiteralPath)
    if (-not (Test-Path -LiteralPath $LiteralPath)) { return }
    if ($DryRun) { Write-HBLog 'INFO' "DryRun: would remove $LiteralPath"; return }
    if ($PSCmdlet.ShouldProcess($LiteralPath,'Remove file or directory')) {
        Remove-Item -LiteralPath $LiteralPath -Recurse -Force -ErrorAction Stop
        Write-HBLog 'INFO' "Removed $LiteralPath"
    }
}
Write-HBLog 'INFO' "Starting cleanup. Aggressive=$Aggressive DryRun=$DryRun"
$paths=@($env:TEMP,'C:\Windows\Temp','C:\Windows\SoftwareDistribution\Download',
    'C:\ProgramData\Microsoft\Windows\WER\ReportQueue','C:\ProgramData\Microsoft\Windows\WER\ReportArchive',
    'C:\ProgramData\Microsoft\Windows\DeliveryOptimization\Cache')
foreach($path in $paths){
    if($path -and (Test-Path -LiteralPath $path -PathType Container)){
        Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue | ForEach-Object { Remove-Safely -LiteralPath $_.FullName }
    }
}
if($Aggressive){
    $userProfiles=Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object { -not $_.Special -and $_.LocalPath -like 'C:\Users\*' }
    foreach($userProfile in $userProfiles){
        $userProfilePath=$userProfile.LocalPath
        foreach($relative in @('AppData\Local\Google\Chrome\User Data\Default\Cache',
            'AppData\Local\Google\Chrome\User Data\Default\GPUCache',
            'AppData\Local\Microsoft\Edge\User Data\Default\Cache',
            'AppData\Local\Microsoft\Edge\User Data\Default\GPUCache')){
            $cache=Join-Path $userProfilePath $relative
            if(Test-Path -LiteralPath $cache -PathType Container){
                Get-ChildItem -LiteralPath $cache -Force -ErrorAction SilentlyContinue | ForEach-Object { Remove-Safely -LiteralPath $_.FullName }
            }
        }
    }
}
if($RemoveInactiveProfiles){
    $cutoff=(Get-Date).AddDays(-$DaysOld)
    $userProfiles=Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object {
        -not $_.Special -and -not $_.Loaded -and $_.LocalPath -like 'C:\Users\*' -and $_.LastUseTime -and $_.LastUseTime -lt $cutoff
    }
    foreach($userProfile in $userProfiles){
        $path=$userProfile.LocalPath
        if($DryRun){Write-HBLog 'INFO' "DryRun: would remove inactive profile $path (last use $($userProfile.LastUseTime))"}
        elseif($PSCmdlet.ShouldProcess($path,"Delete inactive Windows user profile last used $($userProfile.LastUseTime)")){
            Remove-CimInstance -InputObject $userProfile -ErrorAction Stop
            Write-HBLog 'INFO' "Removed inactive profile $path"
        }
    }
}
if($Reboot){
    if($DryRun){Write-HBLog 'INFO' 'DryRun: would reboot.'}
    elseif($PSCmdlet.ShouldProcess($env:COMPUTERNAME,'Restart computer in 60 seconds')){
        shutdown.exe /r /t 60 /c 'System cleanup requested reboot by HB-Admin'
    }
}
Write-HBLog 'INFO' "Cleanup complete. Log: $logFile"

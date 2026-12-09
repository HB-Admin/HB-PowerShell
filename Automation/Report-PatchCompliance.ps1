<#
.SYNOPSIS
    Generate a remote Windows patch and reboot-readiness report.
.DESCRIPTION
    Uses PowerShell remoting to collect hotfix count, last successful Windows Update
    installation timestamp, pending reboot indicators, and last boot time on each target.
    Requires WinRM and permissions to query each computer.
.PARAMETER ComputerList
    Text file containing one computer name per line.
.PARAMETER OutputCsv
    Destination CSV path.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$ComputerList,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$OutputCsv
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$servers=@(Get-Content -LiteralPath $ComputerList -ErrorAction Stop | ForEach-Object{$_.Trim()} | Where-Object{$_ -and -not $_.StartsWith('#')} | Select-Object -Unique)
if(-not $servers.Count){throw 'Computer list contains no target names.'}
$results=foreach($server in $servers){
    Write-Information -MessageData "Processing $server..." -InformationAction Continue
    try{
        Invoke-Command -ComputerName $server -ErrorAction Stop -ScriptBlock {
            $hotfixCount=@(Get-HotFix -ErrorAction Stop).Count
            $wuPath='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\Results\Install'
            $lastWU=$null
            if(Test-Path $wuPath){$lastWU=(Get-ItemProperty -Path $wuPath -Name LastSuccessTime -ErrorAction SilentlyContinue).LastSuccessTime}
            $pending=$false
            $pendingPaths=@('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
            foreach($key in $pendingPaths){if(Test-Path $key){$pending=$true}}
            $sessionManager=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue
            if($sessionManager -and $sessionManager.PSObject.Properties['PendingFileRenameOperations'] -and $sessionManager.PendingFileRenameOperations){$pending=$true}
            $lastBoot=(Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
            [pscustomobject]@{ComputerName=$env:COMPUTERNAME;HotFixCount=$hotfixCount;LastWUDate=$lastWU;PendingReboot=$pending;LastBootTime=$lastBoot;Error=$null}
        }
    }catch{[pscustomobject]@{ComputerName=$server;HotFixCount=$null;LastWUDate=$null;PendingReboot=$null;LastBootTime=$null;Error=$_.Exception.Message}}
}
$directory=Split-Path -Parent $OutputCsv
if($directory -and -not(Test-Path $directory)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
$results|Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
Write-Information -MessageData "Patch compliance report saved to $OutputCsv" -InformationAction Continue
$results

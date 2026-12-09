<#
.SYNOPSIS
    Generate a server uptime report with explicit per-host error status.
.DESCRIPTION
    Reads one computer name per line and queries Win32_OperatingSystem through CIM.
    Failed hosts remain in the CSV with an Error value rather than disappearing.
.PARAMETER ComputerList
    Text file containing computer names.
.PARAMETER OutputCsv
    Destination CSV path.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateScript({Test-Path -LiteralPath $_ -PathType Leaf})][string]$ComputerList,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$OutputCsv
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$servers=@(Get-Content -LiteralPath $ComputerList -ErrorAction Stop|ForEach-Object{$_.Trim()}|Where-Object{$_ -and -not $_.StartsWith('#')}|Select-Object -Unique)
if(-not $servers.Count){throw 'Computer list contains no target names.'}
$report=foreach($server in $servers){
    try{
        $os=Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $server -ErrorAction Stop
        if(-not $os){throw 'Win32_OperatingSystem returned no data.'}
        $lastBoot=$os.LastBootUpTime
        $uptime=(Get-Date)-$lastBoot
        [pscustomobject]@{ComputerName=$server;LastBootTime=$lastBoot;UptimeDays=[math]::Round($uptime.TotalDays,2);Error=$null}
    }catch{
        [pscustomobject]@{ComputerName=$server;LastBootTime=$null;UptimeDays=$null;Error=$_.Exception.Message}
    }
}
$directory=Split-Path -Parent $OutputCsv
if($directory -and -not(Test-Path -LiteralPath $directory -PathType Container)){
    New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop|Out-Null
}
$report|Export-Csv -LiteralPath $OutputCsv -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
Write-Information -MessageData "Server uptime report generated: $OutputCsv" -InformationAction Continue
$report

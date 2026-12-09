[CmdletBinding()]
param([string]$OutputPath)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$profiles=@(Get-VpnConnection -ErrorAction SilentlyContinue)
try{$profiles+=@(Get-VpnConnection -AllUserConnection -ErrorAction Stop)}catch{Write-Verbose "Could not query all-user VPN profiles: $($_.Exception.Message)"}
$activeNames=@(Get-VpnConnection -ErrorAction SilentlyContinue|Where-Object ConnectionStatus -eq 'Connected'|ForEach-Object Name)
$report=$profiles|Sort-Object Name -Unique|ForEach-Object{[pscustomobject]@{Name=$_.Name;ServerAddress=$_.ServerAddress;TunnelType=$_.TunnelType;AuthenticationMethod=($_.AuthenticationMethod -join ',');AllUserConnection=$_.AllUserConnection;ConnectionStatus=if($_.Name -in $activeNames){'Connected'}else{'Disconnected/Not connected'};SplitTunneling=$_.SplitTunneling}}
if($OutputPath){$dir=Split-Path -Parent $OutputPath;if($dir -and -not(Test-Path $dir)){New-Item -ItemType Directory -Path $dir -Force|Out-Null};$report|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8}
$report

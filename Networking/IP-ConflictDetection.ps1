[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^(?:\d{1,3}\.){3}\d{1,3}$')][string]$IPAddress,[string]$InterfaceAlias)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$parsed=$null
if(-not [System.Net.IPAddress]::TryParse($IPAddress,[ref]$parsed) -or $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork){throw 'Provide a valid IPv4 address.'}
$ping=Test-Connection -ComputerName $IPAddress -Count 1 -Quiet -ErrorAction SilentlyContinue
$params=@{IPAddress=$IPAddress;ErrorAction='SilentlyContinue'}
if($InterfaceAlias){$params.InterfaceAlias=$InterfaceAlias}
$neighbors=@(Get-NetNeighbor @params|Where-Object State -notin 'Unreachable','Incomplete')
[pscustomobject]@{IPAddress=$IPAddress;PingResponded=[bool]$ping;NeighborEntries=$neighbors.Count;MacAddresses=($neighbors.LinkLayerAddress -join ',');PossibleConflict=([bool]$ping -or $neighbors.Count -gt 0);Caveat='No response does not prove an address is unused; devices may block ICMP or be offline.'}

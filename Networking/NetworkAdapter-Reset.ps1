[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param([Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name,[ValidateRange(1,60)][int]$WaitSeconds=3)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$adapter=Get-NetAdapter -Name $Name -ErrorAction Stop
if($adapter.Status -eq 'Disabled'){throw "Adapter '$Name' is already disabled."}
if($PSCmdlet.ShouldProcess("$Name ($($adapter.InterfaceDescription))",'Disable and re-enable network adapter')){
    try { Disable-NetAdapter -Name $Name -Confirm:$false -ErrorAction Stop; Start-Sleep -Seconds $WaitSeconds }
    finally { Enable-NetAdapter -Name $Name -Confirm:$false -ErrorAction Stop }
    Get-NetAdapter -Name $Name
}

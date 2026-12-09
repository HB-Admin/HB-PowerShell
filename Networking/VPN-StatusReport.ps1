[CmdletBinding()]
param([string]$OutputPath)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$userProfiles=@(Get-VpnConnection -ErrorAction SilentlyContinue)
$allUserProfiles=@()
try{$allUserProfiles=@(Get-VpnConnection -AllUserConnection -ErrorAction Stop)}catch{Write-Verbose "Could not query all-user VPN profiles: $($_.Exception.Message)"}
$profiles=@($userProfiles)+@($allUserProfiles)
$activeNames=@(
    @($userProfiles)+@($allUserProfiles) | Where-Object ConnectionStatus -eq 'Connected' | ForEach-Object Name | Select-Object -Unique
)
$report=@($profiles|Sort-Object Name -Unique|ForEach-Object{
    [pscustomobject]@{
        Name=$_.Name;ServerAddress=$_.ServerAddress;TunnelType=$_.TunnelType
        AuthenticationMethod=($_.AuthenticationMethod -join ',')
        AllUserConnection=$_.AllUserConnection
        ConnectionStatus=if($_.Name -in $activeNames){'Connected'}else{'Disconnected/Not connected'}
        SplitTunneling=$_.SplitTunneling
    }
})
if($OutputPath){
    $directory=Split-Path -Parent $OutputPath
    if($directory -and -not(Test-Path $directory)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
    $report|Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
}
$report

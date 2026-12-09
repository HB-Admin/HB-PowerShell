<#
.SYNOPSIS
    Run Group Policy refresh on specified remote computers.
.DESCRIPTION
    Uses PowerShell remoting to run gpupdate /force. Reboot is opt-in with -Reboot.
    Supports -WhatIf so no remote command is sent during preview.
.PARAMETER ComputerName
    One or more target computer names.
.PARAMETER Credential
    Optional credential for PowerShell remoting.
.PARAMETER Reboot
    Also restart each target after Group Policy refresh completes.
.EXAMPLE
    .\RunGpUpdateAndReboot.ps1 -ComputerName PC01,PC02 -WhatIf
.EXAMPLE
    .\RunGpUpdateAndReboot.ps1 -ComputerName PC01 -Reboot -Confirm
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$ComputerName,
    [pscredential]$Credential,
    [switch]$Reboot
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
foreach($computer in ($ComputerName|ForEach-Object{$_.Trim()}|Where-Object{$_}|Select-Object -Unique)){
    if(-not $PSCmdlet.ShouldProcess($computer,("Run gpupdate /force{0}" -f $(if($Reboot){' and restart'}else{''})))){continue}
    try{
        $invokeParams=@{ComputerName=$computer;ErrorAction='Stop';ScriptBlock={
            param([bool]$RestartAfterUpdate)
            $output=& gpupdate.exe /force 2>&1
            $exitCode=$LASTEXITCODE
            if($exitCode -ne 0){throw "gpupdate.exe failed with exit code $exitCode. $($output -join ' ')"}
            if($RestartAfterUpdate){Restart-Computer -Force -ErrorAction Stop}
            [pscustomobject]@{ComputerName=$env:COMPUTERNAME;GpUpdateExitCode=$exitCode;RestartRequested=$RestartAfterUpdate;Output=($output -join ' ')}
        };ArgumentList=[bool]$Reboot}
        if($Credential){$invokeParams.Credential=$Credential}
        Invoke-Command @invokeParams
    }catch{
        Write-Error "Failed to process ${computer}: $($_.Exception.Message)"
    }
}

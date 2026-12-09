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
$results=foreach($computer in ($ComputerName|ForEach-Object{$_.Trim()}|Where-Object{$_}|Select-Object -Unique)){
    if(-not $PSCmdlet.ShouldProcess($computer,("Run gpupdate /force{0}" -f $(if($Reboot){' and schedule restart'}else{''})))){
        [pscustomobject]@{ComputerName=$computer;Success=$false;RestartScheduled=$false;Output=$null;Error='Not approved or -WhatIf specified.'}
        continue
    }
    try{
        $invokeParams=@{ComputerName=$computer;ErrorAction='Stop';ScriptBlock={
            param([bool]$RestartAfterUpdate)
            $output=& gpupdate.exe /force 2>&1
            $exitCode=$LASTEXITCODE
            if($exitCode -ne 0){throw "gpupdate.exe failed with exit code $exitCode. $($output -join ' ')"}
            $restartScheduled=$false
            if($RestartAfterUpdate){
                & shutdown.exe /r /t 60 /c 'Group Policy refresh completed; scheduled restart.'
                if($LASTEXITCODE -ne 0){throw "shutdown.exe failed with exit code $LASTEXITCODE."}
                $restartScheduled=$true
            }
            [pscustomobject]@{ComputerName=$env:COMPUTERNAME;GpUpdateExitCode=$exitCode;RestartScheduled=$restartScheduled;Output=($output -join ' ')}
        };ArgumentList=[bool]$Reboot}
        if($Credential){$invokeParams.Credential=$Credential}
        $remoteResult=Invoke-Command @invokeParams
        [pscustomobject]@{ComputerName=$computer;Success=$true;RestartScheduled=[bool]$remoteResult.RestartScheduled;Output=$remoteResult.Output;Error=$null}
    }catch{
        [pscustomobject]@{ComputerName=$computer;Success=$false;RestartScheduled=$false;Output=$null;Error=$_.Exception.Message}
    }
}
$results

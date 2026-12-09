<#
.SYNOPSIS
    Deploy a scheduled PowerShell maintenance task to remote Windows computers.
.DESCRIPTION
    Copies a local script to each target and registers a daily scheduled task running as SYSTEM.
    Requires PowerShell remoting, administrative rights, and Task Scheduler access.
.PARAMETER ComputerName
    Remote target computers.
.PARAMETER ScriptPath
    Local PowerShell script to copy and execute.
.PARAMETER TaskName
    Scheduled task name.
.PARAMETER At
    Daily run time in HH:mm format.
.EXAMPLE
    .\Deploy-RemoteMaintenanceTask.ps1 -ComputerName PC01 -ScriptPath .\Maintenance.ps1 -At '02:00' -WhatIf
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][string[]]$ComputerName,
    [Parameter(Mandatory)][ValidateScript({Test-Path $_ -PathType Leaf})][string]$ScriptPath,
    [ValidateNotNullOrEmpty()][string]$TaskName='HB-RemoteMaintenance',
    [ValidatePattern('^(?:[01]\d|2[0-3]):[0-5]\d$')][string]$At='02:00'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$source=(Resolve-Path $ScriptPath).Path
$results=foreach($computer in $ComputerName){
    if(-not $PSCmdlet.ShouldProcess($computer,"Copy script and register scheduled task '$TaskName'")){continue}
    $session=$null
    try{
        $session=New-PSSession -ComputerName $computer -ErrorAction Stop
        $remoteDir='C:\ProgramData\HB-Admin\Maintenance'
        Invoke-Command -Session $session -ScriptBlock {param($p)New-Item -Path $p -ItemType Directory -Force|Out-Null} -ArgumentList $remoteDir
        $remoteScript=Join-Path $remoteDir ([IO.Path]::GetFileName($source))
        Copy-Item -Path $source -Destination $remoteScript -ToSession $session -Force
        Invoke-Command -Session $session -ScriptBlock {
            param($name,$script,$time)
            $quotedScript='"'+$script+'"'
            $action=New-ScheduledTaskAction -Execute 'PowerShell.exe' -Argument ('-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File '+$quotedScript)
            $trigger=New-ScheduledTaskTrigger -Daily -At ([datetime]::ParseExact($time,'HH:mm',$null))
            $principal=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
            Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Principal $principal -Force -ErrorAction Stop|Out-Null
        } -ArgumentList $TaskName,$remoteScript,$At
        [pscustomobject]@{ComputerName=$computer;Success=$true;TaskName=$TaskName;RemoteScript=$remoteScript;Error=$null}
    }catch{[pscustomobject]@{ComputerName=$computer;Success=$false;TaskName=$TaskName;RemoteScript=$null;Error=$_.Exception.Message}}
    finally{if($session){Remove-PSSession $session}}
}
$results

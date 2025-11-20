<#
.SYNOPSIS
    Deploys the HB Remote Maintenance Script to remote servers and registers
    a scheduled task.

.DESCRIPTION
    - Copies the maintenance script from your repo to remote servers
    - Uses file hashing to avoid unnecessary copies
    - Creates or updates scheduled task (idempotent)
    - Works on Hybrid AD joined, non-Intune devices

.PARAMETER ComputerList
    Path to a text file containing server names.

.PARAMETER TaskTime
    Time (HH:MM) for scheduled task. Default: 02:00

.PARAMETER RemoteScriptRelativePath
    Relative path in repo to maintenance script. Example:
    "Scripts\RemoteMaintenanceTask.ps1"

.EXAMPLE
    .\Deploy-RemoteMaintenanceTask.ps1 -ComputerList .\servers.txt `
        -RemoteScriptRelativePath "Scripts\RemoteMaintenanceTask.ps1"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ComputerList,

    [Parameter()]
    [ValidateScript({ $_ -match '^\d{2}:\d{2}$' })]
    [string]$TaskTime = "02:00",

    [Parameter(Mandatory)]
    [string]$RemoteScriptRelativePath
)

# Paths
$RepoRoot       = $PSScriptRoot
$SourceScript   = Join-Path $RepoRoot $RemoteScriptRelativePath

if (!(Test-Path $SourceScript)) {
    throw "Source maintenance script not found: $SourceScript"
}

$RemoteFolder        = "C:\ProgramData\HB-Automation"
$RemoteScriptName    = Split-Path $RemoteScriptRelativePath -Leaf
$RemoteScriptPath    = Join-Path $RemoteFolder $RemoteScriptName

# Server List
if (!(Test-Path $ComputerList)) {
    throw "Could not find computer list: $ComputerList"
}
$Servers = Get-Content $ComputerList

# Compute local hash
$LocalHash = (Get-FileHash -Path $SourceScript -Algorithm SHA256).Hash

foreach ($Server in $Servers) {
    Write-Host "`n---- Deploying to $Server ----" -ForegroundColor Cyan

    try {
        # Ensure ProgramData folder exists
        Invoke-Command -ComputerName $Server -ScriptBlock {
            param($Path)
            if (!(Test-Path $Path)) {
                New-Item -ItemType Directory -Force -Path $Path | Out-Null
            }
        } -ArgumentList $RemoteFolder

        # UNC path
        $UNC = "\\$Server\c$\ProgramData\HB-Automation\$RemoteScriptName"

        # Determine if copy needed
        $CopyNeeded = $true
        if (Test-Path $UNC) {
            try {
                $RemoteHash = (Get-FileHash -Path $UNC -Algorithm SHA256).Hash
                if ($RemoteHash -eq $LocalHash) {
                    Write-Host "Script already up to date. Skipping copy." -ForegroundColor Yellow
                    $CopyNeeded = $false
                }
            } catch {}
        }

        if ($CopyNeeded) {
            Copy-Item -Path $SourceScript -Destination $UNC -Force
            Write-Host "Copied new maintenance script." -ForegroundColor Green
        }

        # Build Scheduled Task
        $Action     = New-ScheduledTaskAction -Execute "powershell.exe" `
            -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$RemoteScriptPath`""
        $Trigger    = New-ScheduledTaskTrigger -Daily -At ([datetime]::Parse($TaskTime))
        $Principal  = New-ScheduledTaskPrincipal -UserId "SYSTEM" -RunLevel Highest

        # Idempotent task creation/update
        Invoke-Command -ComputerName $Server -ScriptBlock {
            param($Action, $Trigger, $Principal)

            $taskName = "HB-ServerMaintenance"
            $exists = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue

            if (!$exists) {
                Register-ScheduledTask -TaskName $taskName -Action $Action -Trigger $Trigger -Principal $Principal -Force
                Write-Output "Created scheduled task."
            }
            else {
                # Compare arguments to detect change
                if ($exists.Actions[0].Arguments -ne $Action.Arguments) {
                    Register-ScheduledTask -TaskName $taskName -Action $Action -Trigger $Trigger -Principal $Principal -Force
                    Write-Output "Updated existing scheduled task."
                }
                else {
                    Write-Output "Scheduled task already correct. No update needed."
                }
            }
        } -ArgumentList $Action, $Trigger, $Principal

        Write-Host "Deployment complete on $Server" -ForegroundColor Green

    }
    catch {
        Write-Warning "Failed on $Server : $_"
    }
}

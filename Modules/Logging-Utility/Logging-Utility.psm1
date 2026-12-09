function Get-LogFile {
    param([ValidatePattern('^[A-Za-z0-9_-]+
    $root = Join-Path (Split-Path -Parent $PSCommandPath) "..\..\Logs" | Resolve-Path -ErrorAction SilentlyContinue
    if (-not $root) { $root = Join-Path (Split-Path -Parent $PSCommandPath) "..\..\Logs"; New-Item -ItemType Directory -Path $root -Force | Out-Null }
    $ts = (Get-Date).ToString("yyyyMMdd")
    return Join-Path $root ("$Name-$ts.log")
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet("INFO","WARN","ERROR","DEBUG")][string]$Level = "INFO",
        [string]$ScriptName = "script"
    )
    $entry = [PSCustomObject]@{
        Timestamp = (Get-Date).ToString("o")
        Level     = $Level
        Script    = $ScriptName
        Message   = $Message
    }
    $logFile = Get-LogFile -Name $ScriptName
    $entry | ConvertTo-Json -Depth 3 | Out-File -FilePath $logFile -Append -Encoding UTF8
    if ($Level -eq "ERROR") { Write-Host "ERROR: $Message" -ForegroundColor Red } else { Write-Host "${Level}: $Message" }
}

function Write-ErrorLog {
    param([Parameter(Mandatory)][string]$Message, [string]$ScriptName = "script")
    Write-Log -Message $Message -Level "ERROR" -ScriptName $ScriptName
}

Export-ModuleMember -Function Get-LogFile,Write-Log,Write-ErrorLog
)][string]$Name = "script")
    $root = Join-Path (Split-Path -Parent $PSCommandPath) "..\..\Logs" | Resolve-Path -ErrorAction SilentlyContinue
    if (-not $root) { $root = Join-Path (Split-Path -Parent $PSCommandPath) "..\..\Logs"; New-Item -ItemType Directory -Path $root -Force | Out-Null }
    $ts = (Get-Date).ToString("yyyyMMdd")
    return Join-Path $root ("$Name-$ts.log")
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet("INFO","WARN","ERROR","DEBUG")][string]$Level = "INFO",
        [string]$ScriptName = "script"
    )
    $entry = [PSCustomObject]@{
        Timestamp = (Get-Date).ToString("o")
        Level     = $Level
        Script    = $ScriptName
        Message   = $Message
    }
    $logFile = Get-LogFile -Name $ScriptName
    $entry | ConvertTo-Json -Depth 3 | Out-File -FilePath $logFile -Append -Encoding UTF8
    if ($Level -eq "ERROR") { Write-Host "ERROR: $Message" -ForegroundColor Red } else { Write-Host "${Level}: $Message" }
}

function Write-ErrorLog {
    param([Parameter(Mandatory)][string]$Message, [string]$ScriptName = "script")
    Write-Log -Message $Message -Level "ERROR" -ScriptName $ScriptName
}

Export-ModuleMember -Function Get-LogFile,Write-Log,Write-ErrorLog

function Get-LogFile {
    [CmdletBinding()]
    param(
        [ValidatePattern('^[A-Za-z0-9_-]+$')]
        [string]$Name = 'script'
    )
    $rootPath = Join-Path (Split-Path -Parent $PSCommandPath) '..\..\Logs'
    if (-not (Test-Path -LiteralPath $rootPath -PathType Container)) {
        New-Item -ItemType Directory -Path $rootPath -Force -ErrorAction Stop | Out-Null
    }
    $root = (Resolve-Path -LiteralPath $rootPath -ErrorAction Stop).Path
    $timestamp = (Get-Date).ToString('yyyyMMdd')
    Join-Path $root ("$Name-$timestamp.log")
}

function Write-HBLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','WARN','ERROR','DEBUG')][string]$Level = 'INFO',
        [ValidatePattern('^[A-Za-z0-9_-]+$')][string]$ScriptName = 'script'
    )
    $entry = [pscustomobject]@{
        Timestamp = (Get-Date).ToString('o')
        Level     = $Level
        Script    = $ScriptName
        Message   = $Message
    }
    $logFile = Get-LogFile -Name $ScriptName
    $entry | ConvertTo-Json -Depth 3 | Out-File -LiteralPath $logFile -Append -Encoding UTF8 -ErrorAction Stop
    if ($Level -eq 'ERROR') {
        Write-Information -MessageData "ERROR: $Message" -InformationAction Continue
    } else {
        Write-Information -MessageData "$($Level): $Message" -InformationAction Continue
    }
}

function Write-ErrorLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidatePattern('^[A-Za-z0-9_-]+$')][string]$ScriptName = 'script'
    )
    Write-HBLog -Message $Message -Level 'ERROR' -ScriptName $ScriptName
}

Export-ModuleMember -Function Get-LogFile, Write-HBLog, Write-ErrorLog

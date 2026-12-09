<#
.SYNOPSIS
    Report BitLocker protection and encryption status for local fixed drives.
.DESCRIPTION
    Read-only audit using Get-BitLockerVolume. Recovery keys are deliberately never
    read or exported. Run elevated for complete device visibility.
.PARAMETER OutputPath
    Optional CSV report destination.
.EXAMPLE
    .\BitLocker-ComplianceCheck.ps1 -OutputPath .\Reports\BitLocker.csv
#>
[CmdletBinding()]
param([string]$OutputPath = (Join-Path $PSScriptRoot "..\Reports\BitLocker-$env:COMPUTERNAME-$(Get-Date -Format 'yyyyMMdd-HHmmss').csv"))

Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try {
    if (-not (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)) {
        Import-Module BitLocker -ErrorAction Stop
    }
    $report = Get-BitLockerVolume | Where-Object { $_.VolumeType -eq 'OperatingSystem' -or $_.VolumeType -eq 'FixedData' } |
        ForEach-Object {
            [pscustomobject]@{
                ComputerName=$env:COMPUTERNAME
                MountPoint=$_.MountPoint
                VolumeType=$_.VolumeType
                VolumeStatus=$_.VolumeStatus
                ProtectionStatus=$_.ProtectionStatus
                EncryptionMethod=$_.EncryptionMethod
                EncryptionPercentage=$_.EncryptionPercentage
                LockStatus=$_.LockStatus
                IsCompliant=($_.ProtectionStatus -eq 'On' -and $_.EncryptionPercentage -eq 100)
                CheckedAt=Get-Date
            }
        }
    if ($OutputPath) {
        $dir=Split-Path -Parent $OutputPath
        if ($dir -and -not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null }
        $report | Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8
    }
    $report
}
catch { Write-Error "BitLocker audit failed: $($_.Exception.Message)"; throw }

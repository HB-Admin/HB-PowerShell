<#
.SYNOPSIS
    Back up all Group Policy Objects or restore selected backups.
.DESCRIPTION
    Requires the GroupPolicy module and suitable domain permissions.
    Restore mode requires an existing backup directory and restores each backup by BackupId.
.PARAMETER Mode
    Backup or Restore.
.PARAMETER Path
    Backup directory.
#>
[CmdletBinding(SupportsShouldProcess=$true, ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][ValidateSet('Backup','Restore')][string]$Mode,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module GroupPolicy -ErrorAction Stop

if ($Mode -eq 'Backup') {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -ItemType Directory -Force | Out-Null }
    if ($PSCmdlet.ShouldProcess($Path,'Back up all Group Policy Objects')) {
        Backup-Gpo -All -Path $Path -ErrorAction Stop | Out-Null
        Write-Output "GPO backup completed: $Path"
    }
} else {
    if (-not (Test-Path $Path -PathType Container)) { throw "Backup directory does not exist: $Path" }
    $backups = @(Get-GPOBackup -Path $Path -ErrorAction Stop)
    if ($backups.Count -eq 0) { throw "No GPO backups were found in: $Path" }
    foreach ($backup in $backups) {
        if (-not $backup.BackupId) {
            Write-Warning "Skipping backup '$($backup.DisplayName)' because it has no BackupId."
            continue
        }
        if ($PSCmdlet.ShouldProcess($backup.DisplayName,"Restore GPO from backup $($backup.BackupId)")) {
            try {
                Restore-GPO -BackupId $backup.BackupId -Path $Path -Confirm:$false -ErrorAction Stop
                Write-Output "Restored: $($backup.DisplayName)"
            } catch {
                Write-Error "Failed to restore '$($backup.DisplayName)': $($_.Exception.Message)"
            }
        }
    }
}

<#
.SYNOPSIS
    Backup or restore all Group Policy Objects (GPOs).

.DESCRIPTION
    Automates GPO backup and restore using the Group Policy module.
    Allows full GPO backup or restoring from a selected backup folder.

.PARAMETER Mode
    "Backup" or "Restore".

.PARAMETER Path
    Location to store or restore GPO backups.

.EXAMPLE
    .\GPO-BackupAndRestore.ps1 -Mode Backup -Path "C:\GPO-Backups"

.NOTES
    Author  : HB-Admin
    Created : 2025-02-19
    Version : 1.0
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateSet("Backup", "Restore")]
    [string]$Mode,

    [Parameter(Mandatory)]
    [string]$Path
)

Import-Module GroupPolicy -ErrorAction Stop

# Ensure the folder exists
if (!(Test-Path $Path)) {
    New-Item -Path $Path -ItemType Directory -Force | Out-Null
}

switch ($Mode) {
    "Backup" {
        Write-Host "Backing up all GPOs to $Path..."
        Backup-Gpo -All -Path $Path
        Write-Host "Backup complete."
    }

    "Restore" {
        Write-Host "Restoring GPOs from $Path..."

        $backups = Get-GPOBackup -Path $Path
        foreach ($backup in $backups) {
            try {
                Restore-GPO -Guid $backup.Id -Path $Path -Confirm:$false
                Write-Host "Restored: $($backup.DisplayName)"
            }
            catch {
                Write-Warning "Failed to restore $($backup.DisplayName): $_"
            }
        }
        Write-Host "Restore operation completed."
    }
}

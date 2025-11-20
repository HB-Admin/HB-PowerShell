### Windows 11 Upgrade Troubleshooting Automation Script
# This script automates the troubleshooting steps outlined in the guide.
# It includes error handling, logging, and attempts to fix common issues.

# Define log file
$LogFile = "C:\Windows11_Upgrade_Troubleshooting.log"

# Logging function
Function Log {
    Param ([string]$Message)
    $Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    Write-Output "$Timestamp : $Message" | Tee-Object -FilePath $LogFile -Append
}

Log "Starting Windows 11 Upgrade Troubleshooting Script."

# 1. Grant SYSTEM full access to C:\$WINDOWS.~BT
Function Fix-Permissions {
    $Path = "C:\$WINDOWS.~BT"
    if (Test-Path $Path) {
        Log "Granting SYSTEM full access to $Path."
        icacls $Path /grant SYSTEM:F /T | Out-Null
        if ($?) { Log "Permissions updated successfully for $Path." } else { Log "Failed to update permissions for $Path." }
    } else {
        Log "$Path does not exist. Skipping permissions fix."
    }
}
Fix-Permissions

# 2. Reset Windows Update components
Function Reset-WindowsUpdate {
    Log "Resetting Windows Update components."
    Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
    Stop-Service -Name cryptSvc -Force -ErrorAction SilentlyContinue
    Stop-Service -Name bits -Force -ErrorAction SilentlyContinue
    Stop-Service -Name msiserver -Force -ErrorAction SilentlyContinue

    Rename-Item -Path "C:\Windows\SoftwareDistribution" -NewName "SoftwareDistribution.old" -Force -ErrorAction SilentlyContinue
    Rename-Item -Path "C:\Windows\System32\catroot2" -NewName "catroot2.old" -Force -ErrorAction SilentlyContinue

    Start-Service -Name wuauserv -ErrorAction SilentlyContinue
    Start-Service -Name cryptSvc -ErrorAction SilentlyContinue
    Start-Service -Name bits -ErrorAction SilentlyContinue
    Start-Service -Name msiserver -ErrorAction SilentlyContinue

    Log "Windows Update components reset."
}
Reset-WindowsUpdate

# 3. Run DISM commands
Function Run-DISM {
    Log "Running DISM commands."
    dism /Online /Cleanup-Image /CheckHealth | Out-Null
    dism /Online /Cleanup-Image /ScanHealth | Out-Null
    dism /Online /Cleanup-Image /RestoreHealth | Out-Null
    if ($?) {
        Log "DISM completed successfully."
    } else {
        Log "DISM encountered errors."
    }
}
Run-DISM

# 4. Run SFC command
Function Run-SFC {
    Log "Running SFC /scannow."
    sfc /scannow | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Log "SFC completed successfully."
    } elseif ($LASTEXITCODE -eq 1) {
        Log "SFC found and repaired some files."
    } else {
        Log "SFC encountered errors and could not repair files."
    }
}
Run-SFC

# 5. Repair Configuration Manager (ConfigMgr) Client
Function Repair-ConfigMgrClient {
    $CCMExec = Get-Service -Name ccmexec -ErrorAction SilentlyContinue
    if ($CCMExec.Status -eq "Running") {
        Log "Stopping ConfigMgr client service."
        Stop-Service -Name ccmexec -Force
    }

    Log "Repairing ConfigMgr client."
    $ClientLocation = "C:\Windows\ccmsetup\ccmsetup.exe"
    if (Test-Path $ClientLocation) {
        Start-Process -FilePath $ClientLocation -ArgumentList "/repair" -Wait -NoNewWindow
        if ($?) { Log "ConfigMgr client repaired successfully." } else { Log "Failed to repair ConfigMgr client." }
    } else {
        Log "ConfigMgr client setup not found at $ClientLocation. Skipping repair."
    }

    Log "Starting ConfigMgr client service."
    Start-Service -Name ccmexec
}
Repair-ConfigMgrClient

# 6. Final Log
Log "Windows 11 Upgrade Troubleshooting Script completed."

Write-Output "Script execution finished. Check $LogFile for details."

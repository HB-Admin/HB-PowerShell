<#
.SYNOPSIS
    Performs a comprehensive health check of the Microsoft Endpoint Configuration Manager (ConfigMgr / SCCM) client
    installed on a Windows system. This script is designed for administrators to quickly verify client functionality, 
    agent health, connectivity, and readiness for deployments.

.DESCRIPTION
    The script performs the following health checks on the local ConfigMgr client:
        • Client installed and running
        • Client version
        • Site code configuration
        • Last policy retrieval time
        • Last heartbeat / activity time
        • Client status (Active / Inactive)
        • Remediation readiness (checks common CCM agent services)

    All results are written to both:
        • CSV file in C:\HB-Powershell\Reports
        • Log file in C:\HB-Powershell\Logs

.PARAMETER OutputPath
    Optional. Directory where the CSV report is saved. Defaults to C:\HB-Powershell\Reports

.EXAMPLE
    .\HealthCheck-Client.ps1

.EXAMPLE
    .\HealthCheck-Client.ps1 -OutputPath "D:\Reports"

.NOTES
    Author: Harman Badesha
    Date:   2025-11-20
    Version: 1.0
#>

param(
    [string]$OutputPath = "C:\HB-Powershell\Reports"
)

# ================================
#   LOGGING INITIALIZATION
# ================================

$LogPath = "C:\HB-Powershell\Logs"
if (-not (Test-Path $LogPath)) { New-Item -Path $LogPath -ItemType Directory -Force | Out-Null }
if (-not (Test-Path $OutputPath)) { New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null }

$LogFile = Join-Path $LogPath "HealthCheck-Client_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-HBLog {
    param([string]$Message)
    Add-Content -Path $LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`t$Message"
}

Write-HBLog "===== Starting HealthCheck-Client.ps1 ====="

# ================================
#   CHECK CCM CLIENT INSTALLATION
# ================================

$ClientPath = "C:\Windows\CCM"
$ClientService = Get-Service -Name ccmexec -ErrorAction SilentlyContinue

if (-not (Test-Path $ClientPath)) {
    Write-HBLog "CCM client not installed on this machine."
    throw "SCCM/ConfigMgr client not found at $ClientPath"
}

if (-not $ClientService) {
    Write-HBLog "CCM service not found or not installed."
    throw "SCCM client service (ccmexec) not found."
}

# ================================
#   COLLECT CLIENT HEALTH DATA
# ================================

Write-HBLog "Collecting SCCM client health information…"

try {
    # Client version
    $ClientVersion = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\CCMSetup" -ErrorAction SilentlyContinue).ClientVersion

    # Site code
    $SiteCode = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\CCM\LocationServices" -ErrorAction SilentlyContinue).SiteCode

    # Last policy retrieval time
    $PolicyLast = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\CCM\Policy\History" -ErrorAction SilentlyContinue).LastPolicyRetrievalTime

    # Heartbeat discovery is a site-server client activity signal, not a reliable local WMI field.
    # Leave it explicitly unknown rather than report an invented timestamp.
    $Heartbeat = "Not available from local client WMI"

    # Service state is not the same as site-reported client activity.
    $ClientStatus = if ($ClientService.Status -eq "Running") { "ServiceRunning" } else { "ServiceStopped" }

    # A healthy client does not require the transient CCMSetup service to be running.
    $RemediationReady = ($ClientService.Status -eq "Running" -and (Test-Path (Join-Path $ClientPath "CcmExec.exe")))

    # Prepare report object
    $Report = [PSCustomObject]@{
        ComputerName        = $env:COMPUTERNAME
        ClientInstalled     = $true
        ClientVersion       = $ClientVersion
        SiteCode            = $SiteCode
        LastPolicyRetrieval = if ($PolicyLast) { $PolicyLast } else { "Unknown" }
        LastHeartbeat       = if ($Heartbeat) { $Heartbeat } else { "Unknown" }
        ClientStatus        = $ClientStatus
        RemediationReady    = $RemediationReady
    }

    Write-HBLog "Client health data collected successfully."
}
catch {
    Write-HBLog "ERROR collecting client health data: $_"
    throw "Failed to collect SCCM client health information."
}

# ================================
#   EXPORT TO CSV
# ================================

$CsvFile = Join-Path $OutputPath "ClientHealthReport_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"

try {
    $Report | Export-Csv -Path $CsvFile -NoTypeInformation -Force
    Write-HBLog "CSV report saved to $CsvFile"
}
catch {
    Write-HBLog "ERROR writing CSV: $_"
    throw "Failed to write CSV report."
}

Write-HBLog "===== HealthCheck-Client.ps1 completed successfully ====="
Write-Output "Client Health Report generated successfully:"
Write-Output $CsvFile

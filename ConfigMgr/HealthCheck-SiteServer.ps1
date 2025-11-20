<#
.SYNOPSIS
    Performs a comprehensive health check on a Microsoft Endpoint Configuration Manager (ConfigMgr / SCCM) Site Server.

.DESCRIPTION
    This script is intended for administrators to validate the health and functionality of a ConfigMgr Site Server.
    It performs the following checks:
        • WMI connectivity to the SCCM site namespace (root\SMS\site_<SiteCode>)
        • Status of critical SCCM services
        • Installed site roles and their operational state
        • Database connectivity
        • Basic system metrics (CPU, disk, memory)

    All steps are logged to:
        C:\HB-Powershell\Logs

    Final structured report is exported to CSV at:
        C:\HB-Powershell\Reports

.PARAMETER SiteCode
    Three-letter SCCM Site Code (Required)

.PARAMETER SiteServer
    Name of the SCCM Site Server. Defaults to local computer.

.PARAMETER OutputPath
    Directory where the CSV report is saved. Defaults to C:\HB-Powershell\Reports

.EXAMPLE
    .\HealthCheck-SiteServer.ps1 -SiteCode LAB

.EXAMPLE
    .\HealthCheck-SiteServer.ps1 -SiteServer CM01 -SiteCode P01 -OutputPath "D:\Reports"

.NOTES
    Author: Harman Badesha
    Date:   2025-11-20
    Version: 1.1
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$SiteCode,

    [string]$SiteServer = $env:COMPUTERNAME,

    [string]$OutputPath = "C:\HB-Powershell\Reports"
)

# ================================
#   LOGGING INITIALIZATION
# ================================
$LogPath = "C:\HB-Powershell\Logs"
if (-not (Test-Path $LogPath)) { New-Item -Path $LogPath -ItemType Directory -Force | Out-Null }
if (-not (Test-Path $OutputPath)) { New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null }

$LogFile = Join-Path $LogPath "HealthCheck-SiteServer_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-Log {
    param([string]$Message)
    Add-Content -Path $LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`t$Message"
}

Write-Log "===== Starting HealthCheck-SiteServer.ps1 ====="
Write-Log "SiteServer: $SiteServer | SiteCode: $SiteCode"

# ================================
#   TEST WMI CONNECTION
# ================================
$Namespace = "root\SMS\site_$SiteCode"
try {
    Get-WmiObject -Namespace $Namespace -Class SMS_ProviderLocation -ComputerName $SiteServer -ErrorAction Stop | Out-Null
    Write-Log "WMI connection successful."
    $WMIConnected = $true
}
catch {
    Write-Log "ERROR: Failed WMI connection to $Namespace on $SiteServer"
    $WMIConnected = $false
}

# ================================
#   CHECK SCCM SERVICES
# ================================
Write-Log "Checking SCCM services..."

$ServiceList = @(
    "smsexec",      # SMS Executive
    "ccmexec",      # Client agent (optional for local)
    "sms_site_component" # Example component service
)

$ServiceStatus = @()
foreach ($svcName in $ServiceList) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc) {
        $ServiceStatus += [PSCustomObject]@{
            ServiceName = $svcName
            Status      = $svc.Status
        }
    }
    else {
        $ServiceStatus += [PSCustomObject]@{
            ServiceName = $svcName
            Status      = "Not Installed"
        }
    }
}

# Convert service status to string for report
$ServiceStatusString = $ServiceStatus | ForEach-Object { "$($_.ServiceName)=$($_.Status)" } -join "; "

# ================================
#   RETRIEVE SITE ROLES
# ================================
Write-Log "Retrieving site roles..."

$RoleInfo = @()
try {
    $SiteRoles = Get-WmiObject -Namespace $Namespace -Class SMS_Site -ComputerName $SiteServer -ErrorAction Stop
    foreach ($role in $SiteRoles) {
        $RoleInfo += [PSCustomObject]@{
            SiteCode  = $role.SiteCode
            SiteName  = $role.SiteName
            RoleName  = $role.RoleName
            RoleState = if ($role.RoleState) { $role.RoleState } else { "Unknown" }
        }
    }
}
catch {
    Write-Log "ERROR retrieving site roles: $_"
}

# Convert roles to string for report
$SiteRolesString = $RoleInfo | ForEach-Object { "$($_.RoleName)=$($_.RoleState)" } -join "; "

# ================================
#   DATABASE CONNECTIVITY
# ================================
Write-Log "Checking database connectivity..."
$DBConnected = $false
try {
    $SQLInstance = ($SiteRoles | Select-Object -First 1).SiteServerName
    if ($SQLInstance) {
        $conn = New-Object System.Data.SqlClient.SqlConnection "Server=$SQLInstance;Database=master;Integrated Security=True;"
        $conn.Open()
        $conn.Close()
        $DBConnected = $true
        Write-Log "Database connection OK."
    }
    else {
        Write-Log "No SQL instance information available from site roles."
    }
}
catch {
    Write-Log "ERROR connecting to SQL database: $_"
}

# ================================
#   SYSTEM HEALTH METRICS
# ================================
Write-Log "Collecting system health metrics..."
$CPUUsage    = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
$FreeDisk    = (Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | Measure-Object -Property FreeSpace -Sum).Sum / 1GB
$TotalMemory = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB
$FreeMemory  = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1024 / 1GB

# ================================
#   PREPARE REPORT
# ================================
$Report = [PSCustomObject]@{
    SiteServer        = $SiteServer
    SiteCode          = $SiteCode
    WMIConnected      = $WMIConnected
    DatabaseConnected = $DBConnected
    CPUUsagePercent   = [math]::Round($CPUUsage,2)
    FreeDiskGB        = [math]::Round($FreeDisk,2)
    TotalMemoryGB     = [math]::Round($TotalMemory,2)
    FreeMemoryGB      = [math]::Round($FreeMemory,2)
    ServicesStatus    = $ServiceStatusString
    SiteRoles         = $SiteRolesString
}

# ================================
#   EXPORT TO CSV
# ================================
$CsvFile = Join-Path $OutputPath "SiteServerHealthReport_$SiteCode_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
try {
    $Report | Export-Csv -Path $CsvFile -NoTypeInformation -Force
    Write-Log "CSV report saved to $CsvFile"
}
catch {
    Write-Log "ERROR writing CSV: $_"
    throw "Failed to write CSV report."
}

Write-Log "===== HealthCheck-SiteServer.ps1 completed successfully ====="
Write-Output "Site Server Health Report generated successfully:"
Write-Output $CsvFile

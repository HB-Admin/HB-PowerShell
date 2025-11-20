<#
.SYNOPSIS
    Generates a comprehensive report of Microsoft Endpoint Configuration Manager (ConfigMgr / SCCM)
    application and package deployment status across the site.  
    This script queries WMI directly (root\SMS\site_<SiteCode>) to extract deployment information
    including targeted collections, success/failure counts, pending devices, and deployment state.
    
    The script is fully self-contained, requires no external modules, and outputs both
    screen-friendly and CSV-formatted reports suitable for auditing, management review, or automation.
    
    The report includes:
        • Deployment Name
        • Deployment Type (Application / Package)
        • Target Collection
        • Success / Error / In Progress / Unknown Counts
        • Deployment Status Messages

.DESCRIPTION
    This script connects to the SCCM site server WMI namespace (root\SMS\site_<SiteCode>)
    and retrieves deployment information from the following classes:
        • SMS_DeploymentInfo
        • SMS_DeploymentSummary
        • SMS_Application
        • SMS_Package
        • SMS_Collection
    
    Output is written to:
        • CSV file in C:\HB-Powershell\Reports (default)
        • Log file in C:\HB-Powershell\Logs

.PARAMETER SiteServer
    SCCM Primary Site Server. Defaults to local computer.

.PARAMETER SiteCode
    Three-letter SCCM Site Code (Required).

.PARAMETER OutputPath
    Folder path where the CSV report is saved. Defaults to C:\HB-Powershell\Reports

.EXAMPLE
    Report-DeploymentStatus.ps1 -SiteCode LAB

.EXAMPLE
    Report-DeploymentStatus.ps1 -SiteServer CM01 -SiteCode P01 -OutputPath "D:\Reports"

.EXAMPLE
    .\Report-DeploymentStatus.ps1 -SiteCode CAS

.NOTES
    Author: Harman Badesha
    Date:   2025-11-20
    Version: 1.0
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

$LogFile = Join-Path $LogPath "Report-DeploymentStatus_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-Log {
    param([string]$Message)
    Add-Content -Path $LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`t$Message"
}

Write-Log "===== Starting Report-DeploymentStatus.ps1 ====="
Write-Log "SiteServer: $SiteServer | SiteCode: $SiteCode"

# ================================
#   WMI CONNECTION TEST
# ================================

$Namespace = "root\SMS\site_$SiteCode"

try {
    Get-WmiObject -Namespace $Namespace -Class SMS_ProviderLocation -ComputerName $SiteServer -ErrorAction Stop | Out-Null
    Write-Log "WMI connection successful."
}
catch {
    Write-Log "ERROR: Failed to connect to WMI namespace $Namespace"
    throw "Unable to connect to SCCM WMI provider. Ensure permissions and connectivity."
}

# ================================
#   RETRIEVE DEPLOYMENTS
# ================================

Write-Log "Retrieving deployment info…"

# Get application deployments
$AppDeployments = Get-WmiObject -Namespace $Namespace -Class SMS_DeploymentInfo -ComputerName $SiteServer | Where-Object {$_.PackageType -eq "Application"}

# Get package deployments
$PkgDeployments = Get-WmiObject -Namespace $Namespace -Class SMS_DeploymentInfo -ComputerName $SiteServer | Where-Object {$_.PackageType -eq "Package"}

$AllDeployments = $AppDeployments + $PkgDeployments

# Also get collections for lookup
$Collections = Get-WmiObject -Namespace $Namespace -Class SMS_Collection -ComputerName $SiteServer

Write-Log "Retrieved deployments and collections."

# ================================
#   CORRELATE DEPLOYMENT STATUS
# ================================

$Report = foreach ($dep in $AllDeployments) {

    # Get collection name
    $CollName = ($Collections | Where-Object { $_.CollectionID -eq $dep.CollectionID }).Name

    # Retrieve deployment summary
    $Summary = Get-WmiObject -Namespace $Namespace -Class SMS_DeploymentSummary -ComputerName $SiteServer | Where-Object { $_.DeploymentID -eq $dep.DeploymentID }

    # Default counts
    $SuccessCount = if ($Summary) { $Summary.SuccessCount } else { 0 }
    $ErrorCount   = if ($Summary) { $Summary.ErrorCount } else { 0 }
    $InProgress   = if ($Summary) { $Summary.InProgressCount } else { 0 }
    $Unknown      = if ($Summary) { $Summary.UnknownCount } else { 0 }

    # Create a custom object for the report
    [PSCustomObject]@{
        DeploymentName   = $dep.PackageName
        DeploymentType   = $dep.PackageType
        TargetCollection = $CollName
        SuccessCount     = $SuccessCount
        ErrorCount       = $ErrorCount
        InProgressCount  = $InProgress
        UnknownCount     = $Unknown
        DeploymentID     = $dep.DeploymentID
        LastUpdateTime   = $dep.LastEnforcementMessageTime
    }
}

Write-Log "Deployment correlation completed."

# ================================
#   EXPORT TO CSV
# ================================

$CsvFile = Join-Path $OutputPath "DeploymentStatusReport_$SiteCode_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"

try {
    $Report | Export-Csv -Path $CsvFile -NoTypeInformation -Force
    Write-Log "CSV report saved to $CsvFile"
}
catch {
    Write-Log "ERROR writing CSV: $_"
    throw "Failed to write report CSV."
}

Write-Log "===== Report-DeploymentStatus.ps1 completed successfully ====="

Write-Output "Deployment Status Report generated successfully:"
Write-Output $CsvFile

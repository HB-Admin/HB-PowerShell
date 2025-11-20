<#
.SYNOPSIS
    Generates a detailed report of all Microsoft Endpoint Configuration Manager (ConfigMgr)
    Boundary Groups and their associated Boundaries, Site Assignments, Site Systems,
    and Content Location relationships using only native WMI queries.
    
    This script is completely self-contained and does not rely on external modules.
    Its purpose is to provide a comprehensive, auditable, and automation-friendly output
    for SCCM administrators, architects, and support teams. The report includes boundary
    definitions, group membership, site system associations (NEW), content servers,
    fallback configuration, and site assignment mappings.

    The script outputs:
        • Boundary Groups
        • Boundaries assigned to each group
        • Site Systems assigned to each Boundary Group (NEW)
        • Site Assignment relationships
        • Content Location fallback + distribution settings

.DESCRIPTION
    Connects to SCCM’s WMI provider (root\SMS\site_<SiteCode>) and extracts:
        - SMS_BoundaryGroup
        - SMS_BoundaryGroupBoundary
        - SMS_Boundary
        - SMS_BoundaryGroupSiteAssignment
        - SMS_BoundaryGroupContentServer
        - SMS_BoundaryGroupSiteSystem  (NEW)

    Outputs final combined report to CSV.

.PARAMETER SiteServer
    SCCM Primary Site Server. Defaults to local computer.

.PARAMETER SiteCode
    Three-letter SCCM Site Code (Required).

.PARAMETER OutputPath
    Directory where CSV will be written. Defaults to C:\HB-Powershell\Reports.

.EXAMPLE
    Report-BoundaryGroup.ps1 -SiteCode A01

.EXAMPLE
    Report-BoundaryGroup.ps1 -SiteServer CM01 -SiteCode P01 -OutputPath "D:\Reports"

.EXAMPLE
    .\Report-BoundaryGroup.ps1 -SiteCode A01

.NOTES
    Author: Harman Badesha
    Date:   2025-11-20
    Version: 1.1 (with Site System assignment feature added)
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

$LogFile = Join-Path $LogPath "Report-BoundaryGroup_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-Log {
    param([string]$Message)
    Add-Content -Path $LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`t$Message"
}

Write-Log "===== Starting Report-BoundaryGroup.ps1 ====="
Write-Log "SiteServer: $SiteServer | SiteCode: $SiteCode"

# ================================
#   TEST WMI CONNECTION
# ================================

$Namespace = "root\SMS\site_$SiteCode"

try {
    Get-WmiObject -Namespace $Namespace -Class SMS_ProviderLocation -ComputerName $SiteServer -ErrorAction Stop | Out-Null
    Write-Log "WMI connection OK."
}
catch {
    Write-Log "ERROR: Failed WMI connection to $Namespace"
    throw "Unable to connect to SCCM WMI provider. Check permissions and site server."
}

# ================================
#   RETRIEVE WMI DATASETS
# ================================

Write-Log "Retrieving SCCM WMI classes…"

$BoundaryGroups      = Get-WmiObject -Namespace $Namespace -Class SMS_BoundaryGroup -ComputerName $SiteServer
$BoundaryGroupRel     = Get-WmiObject -Namespace $Namespace -Class SMS_BoundaryGroupBoundary -ComputerName $SiteServer
$Boundaries           = Get-WmiObject -Namespace $Namespace -Class SMS_Boundary -ComputerName $SiteServer
$SiteAssignments      = Get-WmiObject -Namespace $Namespace -Class SMS_BoundaryGroupSiteAssignment -ComputerName $SiteServer
$ContentServers       = Get-WmiObject -Namespace $Namespace -Class SMS_BoundaryGroupContentServer -ComputerName $SiteServer
$SiteSystems          = Get-WmiObject -Namespace $Namespace -Class SMS_BoundaryGroupSiteSystem -ComputerName $SiteServer  # NEW

Write-Log "All datasets retrieved."

# ================================
#   CORRELATE TO FINAL REPORT
# ================================

Write-Log "Correlating results…"

$Report = foreach ($bg in $BoundaryGroups) {

    $bgRelations   = $BoundaryGroupRel | Where-Object { $_.GroupID -eq $bg.GroupID }
    $bgAssignments = $SiteAssignments | Where-Object { $_.GroupID -eq $bg.GroupID }
    $bgContent     = $ContentServers  | Where-Object { $_.GroupID -eq $bg.GroupID }
    $bgSiteSystems = $SiteSystems     | Where-Object { $_.GroupID -eq $bg.GroupID }  # NEW

    foreach ($relation in $bgRelations) {

        $boundary = $Boundaries | Where-Object { $_.BoundaryID -eq $relation.BoundaryID }
        $BoundaryType = switch ($boundary.Type) {
            0 { "IP Subnet" }
            1 { "AD Site" }
            2 { "IP Range" }
            3 { "VPN" }
            Default { "Unknown" }
        }

        $SiteAssignment = ($bgAssignments | Select-Object -ExpandProperty SiteCode -ErrorAction SilentlyContinue)

        # If the BG has site systems
        if ($bgSiteSystems.Count -gt 0) {
            foreach ($sys in $bgSiteSystems) {

                # And content servers
                if ($bgContent.Count -gt 0) {
                    foreach ($srv in $bgContent) {
                        [pscustomobject]@{
                            BoundaryGroupName = $bg.Name
                            BoundaryGroupID   = $bg.GroupID
                            BoundaryType      = $BoundaryType
                            BoundaryValue     = $boundary.Value
                            SiteAssignment    = $SiteAssignment

                            SiteSystemName    = $sys.ServerName        # NEW
                            SiteSystemRole    = $sys.RoleName          # NEW
                            IsProtected       = $sys.IsProtected       # NEW
                            IsEnabled         = $sys.IsEnabled         # NEW

                            ContentServerName = $srv.ServerName
                            FallbackEnabled   = $srv.Fallback
                            FallbackMinutes   = $srv.FallbackDelay
                        }
                    }
                }
                else {
                    # BG has site systems, but no content servers
                    [pscustomobject]@{
                        BoundaryGroupName = $bg.Name
                        BoundaryGroupID   = $bg.GroupID
                        BoundaryType      = $BoundaryType
                        BoundaryValue     = $boundary.Value
                        SiteAssignment    = $SiteAssignment

                        SiteSystemName    = $sys.ServerName
                        SiteSystemRole    = $sys.RoleName
                        IsProtected       = $sys.IsProtected
                        IsEnabled         = $sys.IsEnabled

                        ContentServerName = "None"
                        FallbackEnabled   = $false
                        FallbackMinutes   = 0
                    }
                }
            }
        }
        else {
            # BG without Site Systems
            if ($bgContent.Count -gt 0) {
                foreach ($srv in $bgContent) {
                    [pscustomobject]@{
                        BoundaryGroupName = $bg.Name
                        BoundaryGroupID   = $bg.GroupID
                        BoundaryType      = $BoundaryType
                        BoundaryValue     = $boundary.Value
                        SiteAssignment    = $SiteAssignment

                        SiteSystemName    = "None"
                        SiteSystemRole    = "None"
                        IsProtected       = $false
                        IsEnabled         = $false

                        ContentServerName = $srv.ServerName
                        FallbackEnabled   = $srv.Fallback
                        FallbackMinutes   = $srv.FallbackDelay
                    }
                }
            }
            else {
                # No Site Systems & No Content Servers
                [pscustomobject]@{
                    BoundaryGroupName = $bg.Name
                    BoundaryGroupID   = $bg.GroupID
                    BoundaryType      = $BoundaryType
                    BoundaryValue     = $boundary.Value
                    SiteAssignment    = $SiteAssignment

                    SiteSystemName    = "None"
                    SiteSystemRole    = "None"
                    IsProtected       = $false
                    IsEnabled         = $false

                    ContentServerName = "None"
                    FallbackEnabled   = $false
                    FallbackMinutes   = 0
                }
            }
        }
    }
}

Write-Log "Correlation complete."

# ================================
#   EXPORT CSV
# ================================

$CsvFile = Join-Path $OutputPath "BoundaryGroupReport_$SiteCode_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"

try {
    $Report | Export-Csv -Path $CsvFile -NoTypeInformation -Force
    Write-Log "CSV written: $CsvFile"
}
catch {
    Write-Log "ERROR writing CSV: $_"
    throw "Failed to write CSV."
}

Write-Log "===== Script completed successfully ====="

Write-Output "Report generated:"
Write-Output $CsvFile

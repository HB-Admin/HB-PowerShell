<#
.SYNOPSIS
    Export Configuration Manager boundary groups, member boundaries, and associated site systems.
.DESCRIPTION
    Queries documented SMS Provider classes in root\SMS\site_<SiteCode>.
    Uses SMS_BoundaryGroupMembers and SMS_BoundaryGroupSiteSystems. It does not
    invent site-system role or fallback data that these classes do not expose.
.PARAMETER SiteServer
    Configuration Manager SMS Provider server.
.PARAMETER SiteCode
    Three-character Configuration Manager site code.
.PARAMETER OutputPath
    Destination folder for the CSV report.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9]{3}$')][string]$SiteCode,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SiteServer,
    [ValidateNotNullOrEmpty()][string]$OutputPath='C:\HB-Powershell\Reports'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$namespace="root\SMS\site_$SiteCode"
if(-not(Test-Path -LiteralPath $OutputPath -PathType Container)){
    New-Item -Path $OutputPath -ItemType Directory -Force -ErrorAction Stop|Out-Null
}
$logPath='C:\HB-Powershell\Logs'
if(-not(Test-Path -LiteralPath $logPath -PathType Container)){
    New-Item -Path $logPath -ItemType Directory -Force -ErrorAction Stop|Out-Null
}
$logFile=Join-Path $logPath ("Report-BoundaryGroup_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-Log{
    param([string]$Message)
    Add-Content -LiteralPath $logFile -Value ("{0} | {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message) -ErrorAction Stop
}
Write-Log "Starting boundary-group report. Provider=$SiteServer SiteCode=$SiteCode"
try{
    Get-CimInstance -Namespace 'root\SMS' -ClassName SMS_ProviderLocation -ComputerName $SiteServer -Filter "SiteCode='$SiteCode'" -ErrorAction Stop|Out-Null
    $groups=@(Get-CimInstance -Namespace $namespace -ClassName SMS_BoundaryGroup -ComputerName $SiteServer -ErrorAction Stop)
    $members=@(Get-CimInstance -Namespace $namespace -ClassName SMS_BoundaryGroupMembers -ComputerName $SiteServer -ErrorAction Stop)
    $boundaries=@(Get-CimInstance -Namespace $namespace -ClassName SMS_Boundary -ComputerName $SiteServer -ErrorAction Stop)
    $siteSystems=@(Get-CimInstance -Namespace $namespace -ClassName SMS_BoundaryGroupSiteSystems -ComputerName $SiteServer -ErrorAction Stop)
    $boundaryById=@{}
    foreach($boundary in $boundaries){$boundaryById[[string]$boundary.BoundaryID]=$boundary}
    $report=foreach($group in $groups){
        $groupMembers=@($members|Where-Object GroupID -eq $group.GroupID)
        $groupBoundaries=@($groupMembers|ForEach-Object{
            $boundaryById[[string]$_.BoundaryID]
        }|Where-Object{$_}|ForEach-Object{
            $type=switch([int]$_.BoundaryType){
                0 {'IPSubnet'}
                1 {'ActiveDirectorySite'}
                2 {'IPv6Prefix'}
                3 {'IPRange'}
                default {'Unknown'}
            }
            '{0}:{1} ({2})' -f $_.BoundaryID,$type,$_.Value
        })
        $groupSiteSystems=@($siteSystems|Where-Object GroupID -eq $group.GroupID)
        [pscustomobject]@{
            SiteServer=$SiteServer
            SiteCode=$SiteCode
            BoundaryGroupName=$group.Name
            BoundaryGroupID=$group.GroupID
            DefaultSiteCode=$group.DefaultSiteCode
            BoundaryCount=$groupMembers.Count
            Boundaries=($groupBoundaries -join '; ')
            SiteSystemCount=$groupSiteSystems.Count
            SiteSystemNALPaths=(@($groupSiteSystems|ForEach-Object ServerNALPath) -join '; ')
            SiteSystemSiteCodes=(@($groupSiteSystems|ForEach-Object SiteCode|Select-Object -Unique) -join '; ')
            SiteSystemConnectionFlags=(@($groupSiteSystems|ForEach-Object Flags) -join '; ')
            ModifiedOn=$group.ModifiedOn
            ModifiedBy=$group.ModifiedBy
        }
    }
    $csvFile=Join-Path $OutputPath ("BoundaryGroupReport_{0}_{1}.csv" -f $SiteCode,(Get-Date -Format 'yyyyMMdd_HHmmss'))
    $report|Export-Csv -LiteralPath $csvFile -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
    Write-Log "Report generated. Groups=$($groups.Count) Output=$csvFile"
    Write-Output $csvFile
    $report
}catch{
    Write-Log "ERROR: $($_.Exception.Message)"
    throw
}

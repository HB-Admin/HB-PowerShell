<#
.SYNOPSIS
    Report Configuration Manager site-provider, service, SQL, and host health.
.DESCRIPTION
    Uses documented SMS Provider classes. Host metrics and service checks run against
    SiteServer, not the administrator's workstation. SQL connectivity is tested using
    the SQL server and database recorded in SMS_SCI_SiteDefinition. No site configuration
    is modified. Requires provider read access and Windows/SQL connectivity.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9]{3}$')][string]$SiteCode,
    [ValidateNotNullOrEmpty()][string]$SiteServer=$env:COMPUTERNAME,
    [ValidateNotNullOrEmpty()][string]$OutputPath=(Join-Path $PSScriptRoot '..\Reports')
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(-not (Test-Path -LiteralPath $OutputPath -PathType Container)){
    New-Item -Path $OutputPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
}
$logFile=Join-Path $OutputPath ("HealthCheck-SiteServer_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-Log {
    param([Parameter(Mandatory)][string]$Message)
    Add-Content -LiteralPath $logFile -Value ("{0} | {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message) -ErrorAction Stop
}
$namespace="root\SMS\site_$SiteCode"
Write-Log "Starting site-server health check. Provider=$SiteServer SiteCode=$SiteCode"
$cimSession=$null
try {
    $sessionOption=New-CimSessionOption -Protocol Dcom
    $cimSession=New-CimSession -ComputerName $SiteServer -SessionOption $sessionOption -ErrorAction Stop
    Get-CimInstance -CimSession $cimSession -Namespace 'root\SMS' -ClassName SMS_ProviderLocation -Filter "SiteCode='$SiteCode'" -ErrorAction Stop | Out-Null
    $site=Get-CimInstance -CimSession $cimSession -Namespace $namespace -ClassName SMS_Site -ErrorAction Stop |
        Where-Object SiteCode -eq $SiteCode | Select-Object -First 1
    if(-not $site){throw "Site '$SiteCode' was not returned by the SMS Provider."}

    $siteDefinition=Get-CimInstance -CimSession $cimSession -Namespace $namespace -ClassName SMS_SCI_SiteDefinition -Filter "SiteCode='$SiteCode'" -ErrorAction Stop |
        Select-Object -First 1
    $siteSystems=@(Get-CimInstance -CimSession $cimSession -Namespace $namespace -ClassName SMS_SCI_SysResUse -Filter "SiteCode='$SiteCode'" -ErrorAction Stop)

    $services=@(Get-CimInstance -CimSession $cimSession -ClassName Win32_Service -Filter "Name='SMS_EXECUTIVE' OR Name='SMS_SITE_COMPONENT_MANAGER'" -ErrorAction Stop)
    $serviceStatus=foreach($name in 'SMS_EXECUTIVE','SMS_SITE_COMPONENT_MANAGER'){
        $service=$services | Where-Object Name -eq $name | Select-Object -First 1
        [pscustomobject]@{ServiceName=$name;Status=$(if($service){$service.State}else{'NotInstalled'})}
    }

    $sqlServer=if($siteDefinition){[string]$siteDefinition.SQLServerName}else{''}
    $sqlDatabase=if($siteDefinition){[string]$siteDefinition.SQLDatabaseName}else{''}
    $databaseCheck='NotConfigured'
    $databaseError=$null
    if(-not [string]::IsNullOrWhiteSpace($sqlServer) -and -not [string]::IsNullOrWhiteSpace($sqlDatabase)){
        $connection=$null
        try {
            $builder=[System.Data.SqlClient.SqlConnectionStringBuilder]::new()
            $builder.DataSource=$sqlServer
            $builder.InitialCatalog=$sqlDatabase
            $builder.IntegratedSecurity=$true
            $builder.ConnectTimeout=5
            $connection=[System.Data.SqlClient.SqlConnection]::new($builder.ConnectionString)
            $connection.Open()
            $databaseCheck='Connected'
        } catch {
            $databaseCheck='Failed'
            $databaseError=$_.Exception.Message
        } finally {
            if($connection){$connection.Dispose()}
        }
    }

    $processors=@(Get-CimInstance -CimSession $cimSession -ClassName Win32_Processor -ErrorAction Stop)
    $computer=Get-CimInstance -CimSession $cimSession -ClassName Win32_ComputerSystem -ErrorAction Stop
    $operatingSystem=Get-CimInstance -CimSession $cimSession -ClassName Win32_OperatingSystem -ErrorAction Stop
    $disks=@(Get-CimInstance -CimSession $cimSession -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop)
    $freeDiskBytes=($disks | Measure-Object -Property FreeSpace -Sum).Sum
    $freeMemoryGB=[math]::Round(([double]$operatingSystem.FreePhysicalMemory / 1MB),2)
    $roleSummary=@($siteSystems | ForEach-Object {
        '{0} [{1}] {2}' -f $_.RoleName,$_.ItemName,$_.NALPath
    }) -join '; '
    $serviceSummary=@($serviceStatus | ForEach-Object {"$($_.ServiceName)=$($_.Status)"}) -join '; '

    $report=[pscustomobject]@{
        SiteServer=$SiteServer
        SiteCode=$SiteCode
        SiteName=$site.SiteName
        SiteVersion=$site.Version
        SiteStatus=$site.Status
        ProviderConnected=$true
        SqlServer=$sqlServer
        SqlDatabase=$sqlDatabase
        DatabaseStatus=$databaseCheck
        DatabaseError=$databaseError
        CPUUsagePercent=[math]::Round((($processors | Measure-Object -Property LoadPercentage -Average).Average),2)
        FreeDiskGB=[math]::Round(([double]$freeDiskBytes / 1GB),2)
        TotalMemoryGB=[math]::Round(([double]$computer.TotalPhysicalMemory / 1GB),2)
        FreeMemoryGB=$freeMemoryGB
        ServicesStatus=$serviceSummary
        SiteSystemRoleCount=$siteSystems.Count
        SiteSystemRoles=$roleSummary
        CheckedAt=Get-Date
    }
    $csvFile=Join-Path $OutputPath ("SiteServerHealthReport_{0}_{1}.csv" -f $SiteCode,(Get-Date -Format 'yyyyMMdd_HHmmss'))
    $report | Export-Csv -LiteralPath $csvFile -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
    Write-Log "Completed site-server health check. DatabaseStatus=$databaseCheck Output=$csvFile"
    $report
    Write-Output "Report: $csvFile"
} catch {
    Write-Log "ERROR: $($_.Exception.Message)"
    throw
} finally {
    if($cimSession){Remove-CimSession -CimSession $cimSession -ErrorAction SilentlyContinue}
}
<#
.SYNOPSIS
    Export Configuration Manager deployment summary counts for the site.
.DESCRIPTION
    Reads SMS_DeploymentInfo and SMS_DeploymentSummary from the SMS Provider.
    Uses documented deployment names, collection names, feature types, and summary
    count properties. The report is read-only and requires SMS Provider read access.
.PARAMETER SiteCode
    Three-character Configuration Manager site code.
.PARAMETER SiteServer
    SMS Provider server. Defaults to the local computer.
.PARAMETER OutputPath
    Destination folder for the CSV report.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9]{3}$')][string]$SiteCode,
    [ValidateNotNullOrEmpty()][string]$SiteServer=$env:COMPUTERNAME,
    [ValidateNotNullOrEmpty()][string]$OutputPath='C:\HB-Powershell\Reports'
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$namespace="root\SMS\site_$SiteCode"
$logPath='C:\HB-Powershell\Logs'
foreach($folder in @($OutputPath,$logPath)){
    if(-not(Test-Path -LiteralPath $folder -PathType Container)){
        New-Item -Path $folder -ItemType Directory -Force -ErrorAction Stop|Out-Null
    }
}
$logFile=Join-Path $logPath ("Report-DeploymentStatus_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
function Write-Log{
    param([string]$Message)
    Add-Content -LiteralPath $logFile -Value ("{0} | {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Message) -ErrorAction Stop
}
Write-Log "Starting deployment summary report. Provider=$SiteServer SiteCode=$SiteCode"
try{
    Get-CimInstance -Namespace 'root\SMS' -ClassName SMS_ProviderLocation -ComputerName $SiteServer -Filter "SiteCode='$SiteCode'" -ErrorAction Stop|Out-Null
    $deployments=@(Get-CimInstance -Namespace $namespace -ClassName SMS_DeploymentInfo -ComputerName $SiteServer -ErrorAction Stop)
    $summaries=@(Get-CimInstance -Namespace $namespace -ClassName SMS_DeploymentSummary -ComputerName $SiteServer -ErrorAction Stop)
    $summaryById=@{}
    foreach($summary in $summaries){$summaryById[[string]$summary.DeploymentID]=$summary}
    $report=foreach($deployment in $deployments){
        $summary=$summaryById[[string]$deployment.DeploymentID]
        $featureType=if($null -ne $summary){[int]$summary.FeatureType}else{$null}
        $typeName=switch($featureType){
            1 {'Application'}
            2 {'Program'}
            3 {'MobileProgram'}
            4 {'Script'}
            5 {'SoftwareUpdate'}
            6 {'Baseline'}
            7 {'TaskSequence'}
            8 {'ContentDistribution'}
            9 {'DistributionPointGroup'}
            10 {'DistributionPointHealth'}
            11 {'ConfigurationPolicy'}
            28 {'AbstractConfigurationItem'}
            default {'Unknown'}
        }
        [pscustomobject]@{
            SiteServer=$SiteServer
            SiteCode=$SiteCode
            DeploymentName=if($deployment.DeploymentName){$deployment.DeploymentName}else{$deployment.TargetName}
            TargetName=$deployment.TargetName
            DeploymentType=$typeName
            DeploymentID=$deployment.DeploymentID
            TargetCollection=if($deployment.CollectionName){$deployment.CollectionName}else{$summary.CollectionName}
            TargetedCount=if($null -ne $summary){$summary.NumberTargeted}else{$null}
            SuccessCount=if($null -ne $summary){$summary.NumberSuccess}else{$null}
            ErrorCount=if($null -ne $summary){$summary.NumberErrors}else{$null}
            InProgressCount=if($null -ne $summary){$summary.NumberInProgress}else{$null}
            UnknownCount=if($null -ne $summary){$summary.NumberUnknown}else{$null}
            OtherCount=if($null -ne $summary){$summary.NumberOther}else{$null}
            DeploymentTime=if($null -ne $summary){$summary.DeploymentTime}else{$null}
            SummarizationTime=if($null -ne $summary){$summary.SummarizationTime}else{$null}
            SummaryAvailable=($null -ne $summary)
        }
    }
    $csvFile=Join-Path $OutputPath ("DeploymentStatusReport_{0}_{1}.csv" -f $SiteCode,(Get-Date -Format 'yyyyMMdd_HHmmss'))
    $report|Export-Csv -LiteralPath $csvFile -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
    Write-Log "Report generated. DeploymentCount=$($deployments.Count) Output=$csvFile"
    Write-Output $csvFile
    $report
}catch{
    Write-Log "ERROR: $($_.Exception.Message)"
    throw
}

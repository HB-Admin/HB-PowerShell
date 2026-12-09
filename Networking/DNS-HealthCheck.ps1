[CmdletBinding()]
param([Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name,[string[]]$Server)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$targets=if($Server){$Server}else{@('Default resolver')}
foreach($target in $targets){
    try {
        $params=@{Name=$Name;ErrorAction='Stop'}
        if($target -ne 'Default resolver'){$params.Server=$target}
        $answers=Resolve-DnsName @params
        [pscustomobject]@{Name=$Name;Server=$target;Success=$true;RecordCount=@($answers).Count;Addresses=(@($answers|Where-Object IPAddress|ForEach-Object IPAddress)-join ',');Error=$null}
    } catch { [pscustomobject]@{Name=$Name;Server=$target;Success=$false;RecordCount=0;Addresses=$null;Error=$_.Exception.Message} }
}

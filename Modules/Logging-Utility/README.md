# Logging-Utility

Small JSON logging module. Use from scripts:
$modulePath = Join-Path $PSScriptRoot "..\modules\Logging-Utility\Logging-Utility.psm1"
Import-Module $modulePath -Force
Write-Log -Message "test" -Level INFO -ScriptName "MyScript"

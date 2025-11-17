Import-Module Microsoft.Graph.Devices

Connect-MgGraph -Scopes Device.ReadWrite.All

# Age thresholds
$disableThreshold = (Get-Date).AddYears(-1)
$deleteThreshold  = (Get-Date).AddYears(-2)

Write-Host "Disabling devices with last sign-in ≤ $disableThreshold"
# Get devices not signed in for > 1 year and still enabled
$toDisable = Get-MgDevice -All |
  Where-Object {
    $_.ApproximateLastSignInDateTime -and
    ($_.ApproximateLastSignInDateTime -le $disableThreshold) -and
    $_.AccountEnabled
  }

foreach ($dev in $toDisable) {
  Write-Host "Disabling:" $dev.DisplayName "LastSignIn:" $dev.ApproximateLastSignInDateTime
  Update-MgDevice -DeviceId $dev.Id -BodyParameter @{ accountEnabled = $false }
}

# Backup BitLocker recovery key for devices disabled for > 2 years
Write-Host "Backing up BitLocker keys for devices disabled ≥ $deleteThreshold"
$toBackup = Get-MgDevice -All |
  Where-Object {
    $_.ApproximateLastSignInDateTime -and
    ($_.ApproximateLastSignInDateTime -le $deleteThreshold) -and
    (-not $_.AccountEnabled)
  }

$backup = foreach ($dev in $toBackup) {
  Write-Host "Backing up BitLocker for:" $dev.DisplayName
  $keys = Get-MgDeviceBitlockerKey -DeviceId $dev.Id
  [PSCustomObject]@{
    DisplayName = $dev.DisplayName
    DeviceId    = $dev.Id
    LastSignIn  = $dev.ApproximateLastSignInDateTime
    Keys        = ($keys | Select-Object KeyId, Secret)
  }
}

$backup | Export-Csv -Path "DeviceBitlockerBackup.csv" -NoTypeInformation

# Delete devices older than 2 years (after backing up)
Write-Host "Deleting devices with last sign‑in ≤ $deleteThreshold"
foreach ($b in $backup) {
  Write-Host "Deleting:" $b.DisplayName
  Remove-MgDevice -DeviceId $b.DeviceId -Force
}

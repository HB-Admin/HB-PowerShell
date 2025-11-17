# Set the threshold date
$dt = (Get-Date).AddDays(-120)
 
# Connect to Azure AD (or use Connect-MgGraph for Graph SDK)
Connect-AzureAD
 
# Get all devices and filter by last logon timestamp and disabled status
$Devices = Get-AzureADDevice -All $true | Where-Object {
    ($_.ApproximateLastLogonTimeStamp -le $dt) -and ($_.AccountEnabled -eq $false)
}
 
# Remove each stale device
foreach ($Device in $Devices) {
    Remove-AzureADDevice -ObjectId $Device.ObjectId
}

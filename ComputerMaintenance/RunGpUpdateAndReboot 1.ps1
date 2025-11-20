$Credential = Get-Credential

# List of device names
$DeviceList = @(
    "KAL037464",
    "KAL035979",
    "KAL028396",
    "KAL034788",
    "KAL037091",
    "KAL031600",
    "KAL037981",
    "KAL807755",
    "KAL036761",
    "KAL032718",
    "KAL036535",
    "KAL037473",
    "KAL038131",
    "KAL037742",
    "KAL035451",
    "KAL036681",
    "KAL036524",
    "KAL036791",
    "KAL230215",
    "KAL038005",
    "KAL037851",
    "KAL037883",
    "KAL036698",
    "KAL036931",
    "KAL038492",
    "KAL036703",
    "KAL037418",
    "KAL230199",
    "KAL037162"
)

# Command to execute on each remote computer
$Command = {
    Write-Host "Running gpupdate /force on $env:COMPUTERNAME"
    gpupdate /force
    Write-Host "Rebooting $env:COMPUTERNAME"
    Restart-Computer -Force
}

# Loop through each device
foreach ($Device in $DeviceList) {
    # Remove the domain prefix if necessary
    $ComputerName = $Device
    
    try {
        Write-Host "Connecting to $ComputerName..."
        Invoke-Command -ComputerName $ComputerName -ScriptBlock $Command -Credential $Credential
        Write-Host "$ComputerName processed successfully." -ForegroundColor Green
    } catch {
        Write-Host ("Failed to process {0}: {1}" -f $ComputerName, $_.Exception.Message) -ForegroundColor Red
    }
}

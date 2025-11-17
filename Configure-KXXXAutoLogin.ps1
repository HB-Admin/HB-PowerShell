# Registry keys for Auto-Login
$winlogonPath = "HKLM:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon"

# Retrieve Location
$location = (Get-ItemProperty -Path 'HKLM:\Software\Kal Tire' -Name 'Location' -ErrorAction SilentlyContinue).Location

# Validate Location
if (-not $location -or $location.Length -ne 3) {
    Write-EventLog -LogName "Application" -Source "AutoLoginScript" -EntryType Error -EventID 1000 -Message "Invalid Location Detected: $($location)"
    throw "Invalid Location Detected: $($location)"
}

# Build Username
$defaultUser = "K$location"
$defaultDomain = "kaltire.com"

Write-Host "Configuring Auto-Login for user: $defaultUser"

# Set auto-login registry values
Set-ItemProperty -Path $winlogonPath -Name "AutoAdminLogon" -Value "1" -Type String
Set-ItemProperty -Path $winlogonPath -Name "DefaultUserName" -Value $defaultUser -Type String
Set-ItemProperty -Path $winlogonPath -Name "DefaultDomainName" -Value $defaultDomain -Type String

# OPTIONAL — uncomment if password is required!
# Set-ItemProperty -Path $winlogonPath -Name "DefaultPassword" -Value "<PASSWORD>" -Type String

Write-Host "Auto-Login configuration completed."
# Define registry path
$regPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management"

# Set each key individually using New-ItemProperty with -Force
New-ItemProperty -Path $regPath -Name "ClearPageFileAtShutdown" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "DisablePagingExecutive" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "ExistingPageFiles" -Value "\??\C:\pagefile.sys" -PropertyType MultiString -Force
New-ItemProperty -Path $regPath -Name "FeatureSettings" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "HotPatchTableSize" -Value 4096 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "LargeSystemCache" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "ModifiedWriteMaximum" -Value 4 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "NonPagedPoolQuota" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "NonPagedPoolSize" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "PagedPoolQuota" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "PagedPoolSize" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "PagedfileOnOsVolume" -Value 1 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "PagingFiles" -Value "?:\pagefile.sys" -PropertyType MultiString -Force
New-ItemProperty -Path $regPath -Name "PhysicalAddressExtension" -Value 1 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "SecondLevelDataCache" -Value 0 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "SessionPoolSize" -Value 4 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "SessionViewSize" -Value 48 -PropertyType DWord -Force
New-ItemProperty -Path $regPath -Name "SystemPages" -Value 0 -PropertyType DWord -Force

Write-Host "Registry keys created/updated successfully."

# Restart the computer
Restart-Computer -Force
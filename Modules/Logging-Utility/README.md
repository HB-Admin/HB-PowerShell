# Logging Utility PowerShell Module

The Logging Utility module provides a standardized logging framework used across all scripts in this portfolio.  
It ensures consistent:
- Log file structure  
- Timestamps  
- Severity levels (INFO, WARN, ERROR)  
- Error handling  

---

## 📌 Features

- Write logs to file and console
- Supports log rotation
- Automatically creates log directory if missing
- Built for enterprise automation scripts

---

## 📦 Files

- **Logging-Utility.psm1** — main module functions  
- **Logging-Utility.psd1** — module manifest  

---

## 📥 Importing the and using the Module

```powershell
Import-Module "$PSScriptRoot\Logging-Utility.psm1


Write-Log -Message "Script started" -Level INFO
Write-Log -Message "Disk space low" -Level WARN
Write-Log -Message "Process failed" -Level ERROR

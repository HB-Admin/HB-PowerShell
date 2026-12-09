# HB-PowerShell by HB-Admin
This repository contains PowerShell scripts for systems administration, automation, identity, and security that I have created as a System Administrator over the years.

All scripts are written with:
- Clear documentation
- Modular design
- Logging and Error handling
- Beginner-friendly formatting

## Automated validation

GitHub Actions validates the repository on pushes to `main` and `feature/**` branches, on pull requests targeting `main`, and when manually dispatched.

The CI workflow runs on both Ubuntu and Windows and performs:
- **Pester tests** to confirm every `.ps1` file is non-empty and parses without PowerShell syntax errors.
- **PSScriptAnalyzer** across all PowerShell scripts. Error-severity findings fail the workflow; warnings are displayed for review.

Run the same checks locally from the repository root:

```powershell
Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser
Install-Module PSScriptAnalyzer -RequiredVersion 1.24.0 -Scope CurrentUser
Invoke-Pester -Path ./Tests -Output Detailed
Invoke-ScriptAnalyzer -Path . -Recurse -Settings .PSScriptAnalyzerSettings.psd1
```

These are static validation checks. They do not connect to Microsoft Graph, Intune, Active Directory, remote computers, or other live services, and they do not prove that every operational workflow behaves correctly. Service-specific behavior should be covered by additional mocked Pester tests and controlled integration testing.

## Quick start
1. Clone: `git clone https://github.com/HB-Admin/HB-PowerShell.git`
2. Open folder in VS Code: `code .`
3. See folder README files for script details.

## Repo Structure
Folders in the Repo include:
* ActiveDirectory
* Automation
* ConfigMgr
* ComputerMaintenance
* EntraID
* Intune
* Modules
* Networking
* Security

Each folder contains:
- Individual scripts (`.ps1`)
- A README explaining the scripts

More scripts coming soon... :)

## Contact
Harman Badesha — HB-Admin
harman_badesha@outlook.com

BeforeAll {
    $script:repositoryRoot = Split-Path -Parent $PSScriptRoot
    $script:powerShellFiles = @(
        Get-ChildItem -Path $script:repositoryRoot -File -Recurse |
            Where-Object {
                $_.Extension -in '.ps1', '.psm1', '.psd1' -and
                $_.FullName -notmatch '[\\/](\.git|TestResults)[\\/]'
            } |
            Sort-Object FullName
    )
}

Describe 'PowerShell repository integrity' {
    It 'contains PowerShell source files to validate' {
        $script:powerShellFiles.Count | Should -BeGreaterThan 0
    }

    It 'contains no empty PowerShell source files' {
        $emptyFiles = @($script:powerShellFiles | Where-Object Length -eq 0)
        $emptyFiles.FullName | Should -BeNullOrEmpty
    }

    It 'parses every PowerShell source file without syntax errors' {
        $parseFailures = [System.Collections.Generic.List[string]]::new()

        foreach ($file in $script:powerShellFiles) {
            $tokens = $null
            $parseErrors = $null

            [System.Management.Automation.Language.Parser]::ParseFile(
                $file.FullName,
                [ref]$tokens,
                [ref]$parseErrors
            ) | Out-Null

            foreach ($parseError in $parseErrors) {
                $parseFailures.Add(
                    "$($file.FullName):$($parseError.Extent.StartLineNumber) - $($parseError.Message)"
                )
            }
        }

        foreach ($failure in $parseFailures) {
            Write-Information -MessageData "PARSER ERROR: $failure" -InformationAction Continue
        }

        $parseFailures | Should -BeNullOrEmpty
    }

    It 'keeps every discovered PowerShell source file within the repository root' {
        $outsideRoot = @(
            $script:powerShellFiles | Where-Object {
                -not $_.FullName.StartsWith(
                    $script:repositoryRoot,
                    [System.StringComparison]::OrdinalIgnoreCase
                )
            }
        )
        $outsideRoot.FullName | Should -BeNullOrEmpty
    }
}


Describe 'Production safety regression checks' {
    BeforeAll {
        $script:gpoRestore = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'Automation/GPO-BackupAndRestore.ps1') -Raw
        $script:ouMove = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'ActiveDirectory/OU-AutoMove.ps1') -Raw
        $script:passwordReset = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'ActiveDirectory/BulkPassword-Reset.ps1') -Raw
        $script:userCreation = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'ActiveDirectory/BulkUser-Creation.ps1') -Raw
    }

    It 'validates and restores GPO backups using the BackupId property' {
        $script:gpoRestore | Should -Match '\$backup\.BackupId'
        $script:gpoRestore | Should -Match 'Restore-GPO\s+-BackupId\s+\$backup\.BackupId'
        $script:gpoRestore | Should -Not -Match '\$backup\.Id\b'
    }

    It 'requires explicit OU move rules and does not contain a sample production target' {
        $script:ouMove | Should -Match '\[Parameter\(Mandatory\)\].*\[string\]\$RulesCsv'
        $script:ouMove | Should -Not -Match 'contoso\.com'
        $script:ouMove | Should -Match 'Get-ADOrganizationalUnit'
        $script:ouMove | Should -Match '\[Parameter\(Mandatory\)\].*\[string\]\$SearchBase'
        $script:ouMove | Should -Match 'Get-ADUser -LDAPFilter'
        $script:ouMove | Should -Not -Match 'Get-ADObject -LDAPFilter'
        $script:ouMove | Should -Match '\$PSCmdlet\.ShouldProcess'
    }

    It 'protects bulk password resets with ShouldProcess and rejects plaintext CSV passwords' {
        $script:passwordReset | Should -Match 'SupportsShouldProcess'
        $script:passwordReset | Should -Match '\$PSCmdlet\.ShouldProcess'
        $script:passwordReset | Should -Match 'Plain-text NewPassword values are not supported'
        $script:passwordReset | Should -Not -Match 'ConvertTo-SecureString.+AsPlainText'
    }

    It 'does not enable newly created users after any requested group assignment fails' {
        $script:userCreation | Should -Match '(?s)if\(\$groupErrors\.Count\).*?continue.*?if\(\$EnableAccounts\)'
        $script:userCreation | Should -Match 'CreatedDisabled_EnableFailed'
        $script:userCreation | Should -Match 'Get-ADGroup -Identity'
        $script:userCreation | Should -Match 'SupportsShouldProcess'
    }
}


Describe 'Active Directory write-scope contracts' {
    It 'requires an explicit SearchBase before disabling or quarantining inactive accounts' {
        $scriptPath = Join-Path $script:repositoryRoot 'ActiveDirectory/InactiveAccount-Cleanup.ps1'
        $content = Get-Content -LiteralPath $scriptPath -Raw
        $content | Should -Match 'if\(\(\$Disable -or \$QuarantineOU\) -and -not \$SearchBase\)'
        $content | Should -Match '\$userQuery\.SearchBase=\$SearchBase'
    }

    It 'requires an explicit SearchBase for OU auto-move and scopes the AD query to it' {
        $scriptPath = Join-Path $script:repositoryRoot 'ActiveDirectory/OU-AutoMove.ps1'
        $content = Get-Content -LiteralPath $scriptPath -Raw
        $content | Should -Match '\[Parameter\(Mandatory\)\].*\[string\]\$SearchBase'
        $content | Should -Match 'Get-ADUser -LDAPFilter \$Filter -SearchBase \$SearchBase'
    }
}


Describe 'Destructive operation safety' {
    It 'requires an actual CmdletBinding SupportsShouldProcess attribute for destructive commands' {
        $destructiveCommands = @(
            'Add-ADGroupMember','Clear-DnsClientCache','Disable-ADAccount','Disable-NetAdapter',
            'Enable-ADAccount','Enable-NetAdapter','Move-ADObject','New-ADUser','New-MgUser',
            'Register-ScheduledTask','Remove-CimInstance','Remove-Item','Remove-LocalGroupMember',
            'Rename-Item','Restart-Computer','Set-ADAccountPassword','Set-ADUser','Start-Service',
            'Stop-Service','Unregister-ScheduledTask','wevtutil.exe','shutdown.exe','dism.exe',
            'sfc.exe','icacls.exe'
        )
        $unsafeFiles = foreach ($file in $script:powerShellFiles) {
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile(
                $file.FullName, [ref]$tokens, [ref]$parseErrors
            )
            $commands = @($ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst]
            }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ -in $destructiveCommands })
            if ($commands.Count -gt 0) {
                $binding = @($ast.ParamBlock.Attributes | Where-Object {
                    $_.TypeName.FullName -eq 'CmdletBinding'
                } | Select-Object -First 1)
                $supportsShouldProcess = $false
                if ($binding.Count -gt 0) {
                    $argument = $binding[0].NamedArguments | Where-Object {
                        $_.ArgumentName -eq 'SupportsShouldProcess'
                    } | Select-Object -First 1
                    if ($argument -and $argument.Argument.Extent.Text -eq '$true') {
                        $supportsShouldProcess = $true
                    }
                }
                if (-not $supportsShouldProcess) { $file.FullName }
            }
        }
        $unsafeFiles | Should -BeNullOrEmpty
    }
}


Describe 'Configuration Manager WMI contract checks' {
    BeforeAll {
        $script:boundaryReport = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'ConfigMgr/Report-BoundaryGroup.ps1') -Raw
        $script:deploymentReport = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'ConfigMgr/Report-DeploymentStatus.ps1') -Raw
        $script:siteServerHealth = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'ConfigMgr/HealthCheck-SiteServer.ps1') -Raw
    }

    It 'uses the documented plural boundary-group site-systems class and membership class' {
        $script:boundaryReport | Should -Match 'SMS_BoundaryGroupSiteSystems'
        $script:boundaryReport | Should -Match 'SMS_BoundaryGroupMembers'
        $script:boundaryReport | Should -Not -Match 'SMS_BoundaryGroupSiteSystem\b'
        $script:boundaryReport | Should -Not -Match 'SMS_BoundaryGroupBoundary\b'
    }

    It 'maps the documented IPv6 prefix and IP range boundary types correctly' {
        $script:boundaryReport | Should -Match "2 \{'IPv6Prefix'\}"
        $script:boundaryReport | Should -Match "3 \{'IPRange'\}"
    }

    It 'uses documented deployment and summary fields instead of unsupported property names' {
        $script:deploymentReport | Should -Match 'DeploymentName'
        $script:deploymentReport | Should -Match 'TargetName'
        $script:deploymentReport | Should -Match 'NumberSuccess'
        $script:deploymentReport | Should -Match 'NumberErrors'
        $script:deploymentReport | Should -Not -Match 'PackageType|PackageName|LastEnforcementMessageTime'
    }
}


Describe 'Configuration Manager site-server health contracts' {
    BeforeAll {
        $script:siteServerHealth = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'ConfigMgr/HealthCheck-SiteServer.ps1') -Raw
    }

    It 'reads site definitions and site-system roles from their documented classes' {
        $script:siteServerHealth | Should -Match 'SMS_SCI_SiteDefinition'
        $script:siteServerHealth | Should -Match 'SMS_SCI_SysResUse'
        $script:siteServerHealth | Should -Not -Match '\$role\.RoleName|\$role\.RoleState'
    }

    It 'queries host metrics on the requested site server and converts free memory from KB to GB' {
        $script:siteServerHealth | Should -Match 'New-CimSessionOption -Protocol Dcom'
        $script:siteServerHealth | Should -Match 'Get-CimInstance -CimSession \$cimSession'
        $script:siteServerHealth | Should -Match 'FreePhysicalMemory / 1MB'
    }
}


Describe 'Configuration Manager provider namespace contracts' {
    It 'queries SMS_ProviderLocation from the root SMS namespace' {
        foreach ($relativePath in @(
            'ConfigMgr/HealthCheck-SiteServer.ps1',
            'ConfigMgr/Report-BoundaryGroup.ps1',
            'ConfigMgr/Report-DeploymentStatus.ps1'
        )) {
            $content = Get-Content -LiteralPath (Join-Path $script:repositoryRoot $relativePath) -Raw
            $content | Should -Match ([regex]::Escape("-Namespace 'root\SMS'"))
            $content | Should -Not -Match ([regex]::Escape('-Namespace $namespace'))
        }
    }
}

Describe 'Patch compliance registry resilience' {
    It 'handles a missing PendingFileRenameOperations registry value safely' {
        $scriptPath = Join-Path $script:repositoryRoot 'Automation/Report-PatchCompliance.ps1'
        $content = Get-Content -LiteralPath $scriptPath -Raw
        $content.Contains("if(`$sessionManager -and `$sessionManager.PSObject.Properties['PendingFileRenameOperations'] -and `$sessionManager.PendingFileRenameOperations)") | Should -BeTrue
    }
}

Describe 'Template logging contract' {
    It 'checks for Write-Log before attempting error logging' {
        $scriptPath = Join-Path $script:repositoryRoot 'Templates/Script-Template.ps1'
        $content = Get-Content -LiteralPath $scriptPath -Raw
        $content | Should -Match 'Get-Command Write-Log'
        $content | Should -Not -Match 'Get-Command Write-ErrorLog'
    }
}

Describe 'Server uptime report behavior' {
    It 'keeps failed hosts in the exported report while preserving successful host data' {
        $scriptPath = Join-Path $script:repositoryRoot 'Automation/Report-ServerUptime.ps1'
        $inputFile = Join-Path $TestDrive 'computers.txt'
        $outputFile = Join-Path $TestDrive 'uptime.csv'
        @('good01', 'bad01') | Set-Content -LiteralPath $inputFile

        if (-not (Get-Command Get-CimInstance -ErrorAction SilentlyContinue)) {
            Set-Item -Path Function:\Get-CimInstance -Value ([scriptblock]::Create(
                "param(`$ClassName,`$ComputerName) throw 'Get-CimInstance test stub should always be mocked.'"
            ))
        }

        Mock Get-CimInstance {
            if ($ComputerName -eq 'bad01') {
                throw 'Simulated CIM connection failure.'
            }
            [pscustomobject]@{ LastBootUpTime = (Get-Date).AddDays(-2) }
        }

        & $scriptPath -ComputerList $inputFile -OutputCsv $outputFile | Out-Null

        $rows = @(Import-Csv -LiteralPath $outputFile)
        $rows.Count | Should -Be 2
        ($rows | Where-Object ComputerName -eq 'good01').Error | Should -BeNullOrEmpty
        [double]($rows | Where-Object ComputerName -eq 'good01').UptimeDays | Should -BeGreaterThan 1
        ($rows | Where-Object ComputerName -eq 'bad01').Error | Should -Match 'Simulated CIM connection failure'
        ($rows | Where-Object ComputerName -eq 'bad01').UptimeDays | Should -BeNullOrEmpty
    }
}


Describe 'Entra ID bulk provisioning logging contract' {
    It 'uses the unified Write-Log command after successful user creation' {
        $scriptPath = Join-Path $script:repositoryRoot 'EntraID/EntraID-BulkUserCreation.ps1'
        $scriptContent = Get-Content -LiteralPath $scriptPath -Raw
        $scriptContent | Should -Match 'Write-Log -Message "Created user'
        $scriptContent | Should -Not -Match '\bWrite-HBLog\b|\bWrite-ErrorLog\b'
    }
}


Describe 'Repository logging command contract' {
    It 'does not call legacy logger names anywhere in the repository' {
        $legacyLoggerCalls = foreach ($file in $script:powerShellFiles) {
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile(
                $file.FullName, [ref]$tokens, [ref]$parseErrors
            )
            $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and
                    $node.GetCommandName() -in @('Write-HBLog','Write-ErrorLog')
            }, $true) | ForEach-Object { "$($file.FullName):$($_.Extent.StartLineNumber)" }
        }
        $legacyLoggerCalls | Should -BeNullOrEmpty
    }

    It 'exports Write-Log from the logging module' {
        $moduleContent = Get-Content -LiteralPath (Join-Path $script:repositoryRoot 'Modules/Logging-Utility/Logging-Utility.psm1') -Raw
        $moduleContent | Should -Match 'function Write-Log'
        $moduleContent | Should -Match 'Export-ModuleMember -Function Get-LogFile, Write-Log'
        $moduleContent | Should -Not -Match 'Write-HBLog|Write-ErrorLog'
    }
}


Describe 'Privileged script safety contracts' {
    It 'protects the current Windows identity and token groups from local administrator removal' {
        $scriptPath = Join-Path $script:repositoryRoot 'Security/LocalAdmin-Removal.ps1'
        $scriptContent = Get-Content -LiteralPath $scriptPath -Raw
        $scriptContent | Should -Match 'WindowsIdentity\]::GetCurrent'
        $scriptContent | Should -Match 'currentIdentity\.Groups'
        $scriptContent | Should -Match 'currentIdentity\.User\.Value'
    }

    It 'requires and validates the intended Entra tenant and Graph write scope' {
        $scriptPath = Join-Path $script:repositoryRoot 'EntraID/EntraID-BulkUserCreation.ps1'
        $scriptContent = Get-Content -LiteralPath $scriptPath -Raw
        $scriptContent | Should -Match '\$TenantId'
        $scriptContent | Should -Match 'graphContext\.TenantId -ne \$TenantId'
        $scriptContent | Should -Match 'User\.ReadWrite\.All'
    }

    It 'rejects duplicate target names in an Intune rename CSV before making changes' {
        $scriptPath = Join-Path $script:repositoryRoot 'Intune/Intune-BulkDeviceRename.ps1'
        $scriptContent = Get-Content -LiteralPath $scriptPath -Raw
        $scriptContent | Should -Match 'duplicateNames'
        $scriptContent | Should -Match 'Group-Object'
        $scriptContent | Should -Match 'throw "CSV contains duplicate target device name'
    }
}


Describe 'Report output path handling' {
    It 'guards optional parent-directory creation when a filename has no directory component' {
        foreach ($relativePath in @(
            'EntraID/EntraID-DeviceComplianceExport.ps1',
            'EntraID/EntraID-GroupAuditReport.ps1',
            'EntraID/EntraID-MFAStatusReport.ps1',
            'Security/BitLocker-ComplianceCheck.ps1',
            'Security/TLS-ProtocolAudit.ps1'
        )) {
            $content = Get-Content -LiteralPath (Join-Path $script:repositoryRoot $relativePath) -Raw
            $content | Should -Match '\$directory -and|\$dir -and'
        }
    }
}

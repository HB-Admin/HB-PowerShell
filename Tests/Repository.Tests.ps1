BeforeAll {
    $repositoryRoot = Split-Path -Parent $PSScriptRoot
    $powerShellFiles = @(
        Get-ChildItem -Path $repositoryRoot -File -Recurse |
            Where-Object {
                $_.Extension -in '.ps1', '.psm1', '.psd1' -and
                $_.FullName -notmatch '[\\/](\.git|TestResults)[\\/]'
            } |
            Sort-Object FullName
    )
}

Describe 'PowerShell repository integrity' {
    It 'contains PowerShell source files to validate' {
        $powerShellFiles.Count | Should -BeGreaterThan 0
    }

    It 'contains no empty PowerShell source files' {
        $emptyFiles = @($powerShellFiles | Where-Object Length -eq 0)
        $emptyFiles.FullName | Should -BeNullOrEmpty
    }

    It 'parses every PowerShell source file without syntax errors' {
        $parseFailures = [System.Collections.Generic.List[string]]::new()

        foreach ($file in $powerShellFiles) {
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
            $powerShellFiles | Where-Object {
                -not $_.FullName.StartsWith(
                    $repositoryRoot,
                    [System.StringComparison]::OrdinalIgnoreCase
                )
            }
        )
        $outsideRoot.FullName | Should -BeNullOrEmpty
    }
}


Describe 'Production safety regression checks' {
    BeforeAll {
        $gpoRestore = Get-Content -LiteralPath (Join-Path $repositoryRoot 'Automation/GPO-BackupAndRestore.ps1') -Raw
        $ouMove = Get-Content -LiteralPath (Join-Path $repositoryRoot 'ActiveDirectory/OU-AutoMove.ps1') -Raw
        $passwordReset = Get-Content -LiteralPath (Join-Path $repositoryRoot 'ActiveDirectory/BulkPassword-Reset.ps1') -Raw
        $userCreation = Get-Content -LiteralPath (Join-Path $repositoryRoot 'ActiveDirectory/BulkUser-Creation.ps1') -Raw
    }

    It 'validates and restores GPO backups using the BackupId property' {
        $gpoRestore | Should -Match '\$backup\.BackupId'
        $gpoRestore | Should -Match 'Restore-GPO\s+-BackupId\s+\$backup\.BackupId'
        $gpoRestore | Should -Not -Match '\$backup\.Id\b'
    }

    It 'requires explicit OU move rules and does not contain a sample production target' {
        $ouMove | Should -Match '\[Parameter\(Mandatory\)\].*\[string\]\$RulesCsv'
        $ouMove | Should -Not -Match 'contoso\.com'
        $ouMove | Should -Match 'Get-ADOrganizationalUnit'
        $ouMove | Should -Match 'Get-ADUser -LDAPFilter'
        $ouMove | Should -Not -Match 'Get-ADObject -LDAPFilter'
        $ouMove | Should -Match '\$PSCmdlet\.ShouldProcess'
    }

    It 'protects bulk password resets with ShouldProcess and rejects plaintext CSV passwords' {
        $passwordReset | Should -Match 'SupportsShouldProcess'
        $passwordReset | Should -Match '\$PSCmdlet\.ShouldProcess'
        $passwordReset | Should -Match 'Plain-text NewPassword values are not supported'
        $passwordReset | Should -Not -Match 'ConvertTo-SecureString.+AsPlainText'
    }

    It 'does not enable newly created users after any requested group assignment fails' {
        $userCreation | Should -Match '(?s)if\(\$groupErrors\.Count\).*?continue.*?if\(\$EnableAccounts\)'
        $userCreation | Should -Match 'CreatedDisabled_EnableFailed'
        $userCreation | Should -Match 'Get-ADGroup -Identity'
        $userCreation | Should -Match 'SupportsShouldProcess'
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
        $unsafeFiles = foreach ($file in $powerShellFiles) {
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
        $boundaryReport = Get-Content -LiteralPath (Join-Path $repositoryRoot 'ConfigMgr/Report-BoundaryGroup.ps1') -Raw
        $deploymentReport = Get-Content -LiteralPath (Join-Path $repositoryRoot 'ConfigMgr/Report-DeploymentStatus.ps1') -Raw
        $siteServerHealth = Get-Content -LiteralPath (Join-Path $repositoryRoot 'ConfigMgr/HealthCheck-SiteServer.ps1') -Raw
    }

    It 'uses the documented plural boundary-group site-systems class and membership class' {
        $boundaryReport | Should -Match 'SMS_BoundaryGroupSiteSystems'
        $boundaryReport | Should -Match 'SMS_BoundaryGroupMembers'
        $boundaryReport | Should -Not -Match 'SMS_BoundaryGroupSiteSystem\b'
        $boundaryReport | Should -Not -Match 'SMS_BoundaryGroupBoundary\b'
    }

    It 'maps the documented IPv6 prefix and IP range boundary types correctly' {
        $boundaryReport | Should -Match "2 \{'IPv6Prefix'\}"
        $boundaryReport | Should -Match "3 \{'IPRange'\}"
    }

    It 'uses documented deployment and summary fields instead of unsupported property names' {
        $deploymentReport | Should -Match 'DeploymentName'
        $deploymentReport | Should -Match 'TargetName'
        $deploymentReport | Should -Match 'NumberSuccess'
        $deploymentReport | Should -Match 'NumberErrors'
        $deploymentReport | Should -Not -Match 'PackageType|PackageName|LastEnforcementMessageTime'
    }
}


Describe 'Configuration Manager site-server health contracts' {
    BeforeAll {
        $siteServerHealth = Get-Content -LiteralPath (Join-Path $repositoryRoot 'ConfigMgr/HealthCheck-SiteServer.ps1') -Raw
    }

    It 'reads site definitions and site-system roles from their documented classes' {
        $siteServerHealth | Should -Match 'SMS_SCI_SiteDefinition'
        $siteServerHealth | Should -Match 'SMS_SCI_SysResUse'
        $siteServerHealth | Should -Not -Match '\$role\.RoleName|\$role\.RoleState'
    }

    It 'queries host metrics on the requested site server and converts free memory from KB to GB' {
        $siteServerHealth | Should -Match 'New-CimSessionOption -Protocol Dcom'
        $siteServerHealth | Should -Match 'Get-CimInstance -CimSession \$cimSession'
        $siteServerHealth | Should -Match 'FreePhysicalMemory / 1MB'
    }
}

Describe 'Server uptime report behavior' {
    It 'keeps failed hosts in the exported report while preserving successful host data' {
        $scriptPath = Join-Path $repositoryRoot 'Automation/Report-ServerUptime.ps1'
        $inputFile = Join-Path $TestDrive 'computers.txt'
        $outputFile = Join-Path $TestDrive 'uptime.csv'
        @('good01', 'bad01') | Set-Content -LiteralPath $inputFile

        if (-not (Get-Command Get-CimInstance -ErrorAction SilentlyContinue)) {
            function Get-CimInstance {
                param([string]$ClassName, [string]$ComputerName)
                throw 'Get-CimInstance test stub should always be mocked.'
            }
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

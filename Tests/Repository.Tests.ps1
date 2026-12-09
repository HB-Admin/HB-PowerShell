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
            Write-Host "PARSER ERROR: $failure"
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

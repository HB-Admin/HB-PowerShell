BeforeAll {
    $repositoryRoot = Split-Path -Parent $PSScriptRoot
    $scriptFiles = @(
        Get-ChildItem -Path $repositoryRoot -Filter '*.ps1' -File -Recurse |
            Where-Object {
                $_.FullName -notmatch '[\\/](\.git|TestResults)[\\/]'
            } |
            Sort-Object FullName
    )
}

Describe 'PowerShell repository integrity' {
    It 'contains PowerShell scripts to validate' {
        $scriptFiles.Count | Should -BeGreaterThan 0
    }

    It 'contains no empty PowerShell scripts' {
        $emptyFiles = @($scriptFiles | Where-Object Length -eq 0)
        $emptyFiles.FullName | Should -BeNullOrEmpty
    }

    It 'parses every PowerShell script without syntax errors' {
        $parseFailures = [System.Collections.Generic.List[string]]::new()

        foreach ($file in $scriptFiles) {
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

        $parseFailures | Should -BeNullOrEmpty
    }

    It 'keeps every script within the repository root' {
        $outsideRoot = @(
            $scriptFiles | Where-Object {
                -not $_.FullName.StartsWith(
                    $repositoryRoot,
                    [System.StringComparison]::OrdinalIgnoreCase
                )
            }
        )
        $outsideRoot.FullName | Should -BeNullOrEmpty
    }
}

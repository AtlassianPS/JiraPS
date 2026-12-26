#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

Describe 'Product module lifecycle' -Tag Unit {
    BeforeAll {
        . "$PSScriptRoot/../../Helpers/TestTools.ps1"

        $script:moduleToTest = Initialize-TestEnvironment
    }

    It 'disconnects every connection when Jira is removed' {
        # A separate runspace, because the other test files use the module of this one.
        $powerShell = [PowerShell]::Create()
        try {
            $null = $powerShell.AddScript({
                    param($modulePath)

                    Import-Module $modulePath
                    $registry = & (Get-Module JiraPS) { $script:ConnectionRegistry }
                    $connection = $registry.NewCandidate('lifecycle', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $null)
                    $connection.SetValidationResult('Server', $null)
                    $null = $registry.Register($connection, $true)

                    Remove-Module JiraPS
                    $connection.State
                    try { $registry.Resolve($null) } catch { $_.Exception.Message }

                    Import-Module $modulePath
                    @(Get-JiraConnection).Count
                    try { Get-JiraIssue -Key TEST-1 -Connection $connection } catch { $_.Exception.Message }
                }).AddArgument($moduleToTest)
            $result = $powerShell.Invoke()
        }
        finally { $powerShell.Dispose() }

        $result.Count | Should -Be 4
        $result[0] | Should -Be 'Disconnected'
        $result[1] | Should -BeLike '*was removed or reimported*'
        $result[2] | Should -Be 0
        $result[3] | Should -BeLike '*another PowerShell runspace or an earlier import*'
    }
}

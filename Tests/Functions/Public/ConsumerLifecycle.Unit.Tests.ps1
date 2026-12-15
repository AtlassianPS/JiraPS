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

    It 'preserves shared connections when Jira unloads and imports again' {
        $jira = New-TestJiraConnection -Name lifecycle-jira
        $otherRegistry = Get-AtlassianConnectionRegistry -Product TestProduct
        $other = $otherRegistry.NewCandidate('lifecycle-other', 'https://other.example.com', 'Anonymous', $null, $null, $null)
        $other.SetValidationResult('Server', $null)
        $null = $otherRegistry.Register($other, $false)
        try {
            Remove-Module JiraPS -Force

            $jira.State | Should -Be 'Active'
            $other.State | Should -Be 'Active'
            Import-Module $moduleToTest -Global

            (Get-JiraConnection -Name lifecycle-jira).InstanceId | Should -Be $jira.InstanceId
            (Get-AtlassianConnectionRegistry -Product TestProduct).Default.InstanceId | Should -Be $other.InstanceId
        }
        finally {
            $jira.Dispose()
            $other.Dispose()
        }
    }
}

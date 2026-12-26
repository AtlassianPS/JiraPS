#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

BeforeAll {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {

    Describe 'Resolve-JiraIssueObject' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
        }

        BeforeEach {
            $script:context = New-TestJiraConnection -Name nested-issue -PersonalAccessToken source-secret -Username source-user
        }

        AfterEach {
            $context.Dispose()
        }

        It 'resolves a stub through the command connection' {
            Mock Get-JiraIssue { [AtlassianPS.JiraPS.Issue]@{ Key = $Issue.Key; RestURL = 'https://jira.example.com/rest/api/2/issue/TEST-1' } }
            $result = Resolve-JiraIssueObject -InputObject ([AtlassianPS.JiraPS.Issue]@{ Key = 'TEST-1' }) -RequestContext $context

            $result.Key | Should -Be 'TEST-1'
            Should -Invoke Get-JiraIssue -Exactly 1 -ParameterFilter {
                $Issue.Key -eq 'TEST-1' -and [Object]::ReferenceEquals($Connection, $script:context)
            }
        }

        It 'returns a resolved issue without another request' {
            Mock Get-JiraIssue { throw 'Unexpected issue lookup.' }
            $issue = [AtlassianPS.JiraPS.Issue]@{ Key = 'TEST-1'; RestURL = 'https://jira.example.com/rest/api/2/issue/TEST-1' }

            [Object]::ReferenceEquals((Resolve-JiraIssueObject -InputObject $issue -RequestContext $context), $issue) | Should -BeTrue
            Should -Invoke Get-JiraIssue -Times 0
        }

        It 'rejects a resolved issue from another site without another request' {
            Mock Get-JiraIssue { throw 'Unexpected issue lookup.' }
            $issue = [AtlassianPS.JiraPS.Issue]@{ Key = 'TEST-1'; RestURL = 'https://other.example.com/rest/api/2/issue/TEST-1' }

            { Resolve-JiraIssueObject -InputObject $issue -RequestContext $context } | Should -Throw -ErrorId 'JiraObjectOrigin.OtherConnection'
            Should -Invoke Get-JiraIssue -Times 0
        }
    }
}

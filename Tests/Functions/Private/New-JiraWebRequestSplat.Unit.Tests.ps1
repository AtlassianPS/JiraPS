#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "New-JiraWebRequestSplat" -Tag 'Unit' {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
        }

        It "defaults ContentType only when a body is supplied" {

            $withBody = New-JiraWebRequestSplat -RequestContext (Get-JiraConnection -Default) -Uri 'https://jira.example.com/rest/api/2/issue' -Method Post -Headers @{} -Body '{}' -DefaultContentType 'application/json; charset=utf-8'
            $withoutBody = New-JiraWebRequestSplat -RequestContext (Get-JiraConnection -Default) -Uri 'https://jira.example.com/rest/api/2/issue' -Method Post -Headers @{} -InFile './attachment.bin' -DefaultContentType 'application/json; charset=utf-8'

            $withBody.ContentType | Should -Be 'application/json; charset=utf-8'
            $withoutBody.ContainsKey('ContentType') | Should -BeFalse
        }

        It "honors explicit Content-Type header and removes it from Headers" {

            $headers = @{
                'Content-Type' = 'text/plain'
                'X-Trace'      = 'abc123'
            }
            $result = New-JiraWebRequestSplat -RequestContext (Get-JiraConnection -Default) -Uri 'https://jira.example.com/rest/api/2/issue' -Method Post -Headers $headers -Body '{}'

            $result.ContentType | Should -Be 'text/plain'
            $result.Headers['X-Trace'] | Should -Be 'abc123'
            $result.Headers.ContainsKey('Content-Type') | Should -BeFalse
        }

        It 'uses the context web session and blocks automatic redirects' {
            $context = Get-JiraConnection -Default
            $result = New-JiraWebRequestSplat -RequestContext $context -Uri https://jira.example.com/rest/api/2/myself -Method Get -Headers @{}
            [Object]::ReferenceEquals($result.WebSession, $context.GetWebSession()) | Should -BeTrue
            $result.MaximumRedirection | Should -Be 0
        }

        It 'disables native debug output, which would show headers and bodies' {
            $result = New-JiraWebRequestSplat -RequestContext (Get-JiraConnection -Default) -Uri https://jira.example.com/rest/api/2/myself -Method Get -Headers @{}
            $result.Debug | Should -BeFalse
            $result.Verbose | Should -BeFalse
        }
    }
}

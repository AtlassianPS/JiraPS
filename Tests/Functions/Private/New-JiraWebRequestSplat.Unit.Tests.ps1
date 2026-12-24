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

        It 'sends a <Case> body as <Expected>' -ForEach @(
            @{ Case = 'string'; Body = 'Müller'; Expected = 'Müller' }
            @{ Case = 'null'; Body = $null; Expected = 'null' }
            @{ Case = 'structured'; Body = @{ name = 'Müller' }; Expected = '{"name":"Müller"}' }
        ) {
            $result = New-JiraWebRequestSplat -RequestContext (Get-JiraConnection -Default) -Uri https://jira.example.com/rest/api/2/issue -Method Post -Headers @{} -Body $Body

            , $result.Body | Should -BeOfType ([Byte[]])
            [Text.Encoding]::UTF8.GetString($result.Body) | Should -BeExactly $Expected
        }

        It 'sends a byte array body unchanged' {
            $bytes = [Byte[]](0, 255, 1)
            $result = New-JiraWebRequestSplat -RequestContext (Get-JiraConnection -Default) -Uri https://jira.example.com/rest/api/2/issue -Method Post -Headers @{} -Body $bytes -ContentType 'application/octet-stream'

            , $result.Body | Should -BeOfType ([Byte[]])
            [Object]::ReferenceEquals($result.Body, $bytes) | Should -BeTrue
        }

        It 'rejects a structured body for a non-JSON content type' {
            { New-JiraWebRequestSplat -RequestContext (Get-JiraConnection -Default) -Uri https://jira.example.com/rest/api/2/issue -Method Post -Headers @{} -Body @{ a = 1 } -ContentType 'text/plain' } |
                Should -Throw '*require a JSON ContentType*'
        }

        It 'adds the authorization header without changing the caller headers' {
            $connection = New-TestJiraConnection -Name splat-auth -PersonalAccessToken sentinel-token
            $headers = @{ 'X-Trace' = 'abc123' }
            try { $result = New-JiraWebRequestSplat -RequestContext $connection -Uri https://jira.example.com/rest/api/2/myself -Method Get -Headers $headers }
            finally { $connection.Dispose() }

            $result.Headers['Authorization'] | Should -Be 'Bearer sentinel-token'
            $headers.Keys | Should -Be 'X-Trace'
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

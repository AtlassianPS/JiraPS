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

    Describe 'Resolve-JiraResourceUri' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:gateway = New-TestJiraConnection -Name uri-gateway -Candidate -BaseUri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -SiteUri https://site.atlassian.net -CloudId 11111111-1111-1111-1111-111111111111
            $script:server = New-TestJiraConnection -Name uri-server -Candidate -BaseUri https://jira.example.com/jira
            $script:forwarded = New-TestJiraConnection -Name uri-forwarded -Candidate -BaseUri http://localhost:8080/jira -SiteUri https://jira.example.com/tracker
        }
        AfterAll {
            $gateway.Dispose()
            $server.Dispose()
            $forwarded.Dispose()
        }

        It 'preserves relative queries and the Cloud gateway prefix' {
            $result = Resolve-JiraResourceUri -Uri '/rest/api/2/search?jql=project%3DTEST&startAt=5' -RequestContext $gateway

            $result.AbsoluteUri | Should -Be 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/search?jql=project%3DTEST&startAt=5'
        }

        It 'maps matching Cloud REST links and preserves their query' {
            (Resolve-JiraResourceUri -Uri 'https://site.atlassian.net/rest/api/3/issue/1?fields=summary' -RequestContext $gateway).AbsoluteUri |
                Should -Be 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/3/issue/1?fields=summary'
        }

        It 'preserves a Data Center application context path' {
            (Resolve-JiraResourceUri -Uri '/rest/api/2/issue/TEST-1' -RequestContext $server).AbsoluteUri | Should -Be 'https://jira.example.com/jira/rest/api/2/issue/TEST-1'
        }

        It 'sends a Data Center link that names the site to the endpoint: <Link>' -ForEach @(
            @{ Link = 'https://jira.example.com/tracker/rest/api/2/issue/1?fields=summary'; Request = 'http://localhost:8080/jira/rest/api/2/issue/1?fields=summary' }
            @{ Link = 'https://jira.example.com/tracker/secure/attachment/1/100%25%20coverage.txt'; Request = 'http://localhost:8080/jira/secure/attachment/1/100%25%20coverage.txt' }
            @{ Link = 'http://localhost:8080/jira/rest/api/2/issue/1'; Request = 'http://localhost:8080/jira/rest/api/2/issue/1' }
        ) {
            (Resolve-JiraResourceUri -Uri $Link -RequestContext $forwarded).AbsoluteUri | Should -Be $Request
        }

        It 'rejects a link outside the site and the endpoint: <Link>' -ForEach @(
            @{ Link = 'https://jira.example.com/rest/api/2/issue/1' }
            @{ Link = 'https://jira.example.com/tracker-old/rest/api/2/issue/1' }
            @{ Link = 'http://jira.example.com/tracker/rest/api/2/issue/1' }
            @{ Link = 'https://other.example.com/tracker/rest/api/2/issue/1' }
        ) {
            { Resolve-JiraResourceUri -Uri $Link -RequestContext $forwarded } | Should -Throw '*does not belong*'
        }

        It 'sends a link to the endpoint when <Endpoint> and <Site> share a host: <Link>' -ForEach @(
            @{ Endpoint = 'https://jira.example'; Site = 'https://jira.example/tracker'; Link = 'https://jira.example/tracker/rest/api/2/issue/1?fields=summary'; Request = 'https://jira.example/rest/api/2/issue/1?fields=summary' }
            @{ Endpoint = 'https://jira.example'; Site = 'https://jira.example/tracker'; Link = 'https://jira.example/rest/api/2/issue/1'; Request = 'https://jira.example/rest/api/2/issue/1' }
            @{ Endpoint = 'https://jira.example/tracker'; Site = 'https://jira.example'; Link = 'https://jira.example/rest/api/2/issue/1'; Request = 'https://jira.example/tracker/rest/api/2/issue/1' }
            @{ Endpoint = 'https://jira.example/tracker'; Site = 'https://jira.example'; Link = 'https://jira.example/tracker/rest/api/2/issue/1'; Request = 'https://jira.example/tracker/rest/api/2/issue/1' }
        ) {
            $connection = New-TestJiraConnection -Name uri-overlap -Candidate -BaseUri $Endpoint -SiteUri $Site
            try {
                $resolved = Resolve-JiraResourceUri -Uri $Link -RequestContext $connection

                $resolved.AbsoluteUri | Should -Be $Request
                (Resolve-JiraResourceUri -Uri $resolved -RequestContext $connection).AbsoluteUri | Should -Be $Request
            }
            finally { $connection.Dispose() }
        }

        It 'rejects another installation below the endpoint: <Link>' -ForEach @(
            @{ Link = 'https://jira.example/tracker/rest/api/2/issue/1' }
            @{ Link = '/tracker/rest/api/2/issue/1?fields=summary' }
            @{ Link = '/apps/tracker/rest/api/2/issue/1' }
            @{ Link = 'https://jira.example/tracker/secure/attachment/1/report.txt' }
            @{ Link = '/tracker/secure/attachment/1/report.txt' }
            @{ Link = '/secure/tracker/rest/api/2/issue/1' }
            @{ Link = '/secure/tracker/secure/attachment/1/report.txt' }
        ) {
            $connection = New-TestJiraConnection -Name uri-root -Candidate -BaseUri https://jira.example
            try {
                { Resolve-JiraResourceUri -Uri $Link -RequestContext $connection } | Should -Throw '*does not belong*'
                (Resolve-JiraResourceUri -Uri '/secure/attachment/1/rest.txt?from=/a/rest/b' -RequestContext $connection).AbsoluteUri |
                    Should -Be 'https://jira.example/secure/attachment/1/rest.txt?from=/a/rest/b'
            }
            finally { $connection.Dispose() }
        }

        It 'keeps the Cloud gateway to the REST API of the site' {
            { Resolve-JiraResourceUri -Uri 'https://site.atlassian.net/secure/attachment/1/a.txt' -RequestContext $gateway } | Should -Throw '*does not belong*'
        }

        It 'rejects foreign origins, other gateways and path escapes' -ForEach @(
            @{ Resource = 'https://foreign.example.com/rest/api/2/issue/1' }
            @{
                Resource = 'https://api.atlassian.com/ex/jira/22222222-2222-2222-2222-222222222222/rest/api/2/issue/1'
            }
            @{ Resource = '//foreign.example.com/rest/api/2/issue/1' }
            @{ Resource = '/rest/../private' }
            @{ Resource = '/rest/%2e%2e/private' }
            @{ Resource = '/rest/%252e%252e/private' }
            @{ Resource = '/rest/%25%32%65%25%32%65/private' }
            @{ Resource = '/rest/%25252fprivate' }
            @{ Resource = '/rest/api/2/issue/1#fragment' }
        ) {
            { Resolve-JiraResourceUri -Uri $Resource -RequestContext $gateway } | Should -Throw
        }

        It 'rejects absolute URLs outside the Data Center application path' {
            { Resolve-JiraResourceUri -Uri 'https://jira.example.com/other/rest/api/2/issue/1' -RequestContext $server } | Should -Throw
        }

        It 'preserves escaped percent characters in a Data Center resource path' {
            $resource = 'https://jira.example.com/jira/secure/attachment/1/100%25%20coverage.txt'

            (Resolve-JiraResourceUri -Uri $resource -RequestContext $server).AbsoluteUri | Should -Be $resource
        }
    }
}

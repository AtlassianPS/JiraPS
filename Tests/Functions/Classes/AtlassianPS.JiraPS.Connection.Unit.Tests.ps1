#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingConvertToSecureStringWithPlainText', '', Justification = 'Nonsecret unit-test credential fixture.')]
param()

Describe 'AtlassianPS.JiraPS.Connection' -Tag Unit {
    BeforeAll {
        . "$PSScriptRoot/../../Helpers/TestTools.ps1"

        $script:moduleToTest = Initialize-TestEnvironment
    }

    BeforeEach {
        $script:registry = [AtlassianPS.JiraPS.ConnectionRegistry]::new()
        $script:candidate = $registry.NewCandidate('test', 'https://example.atlassian.net/jira/', 'Anonymous', $null, $null, $null, $null)
    }

    AfterEach {
        $candidate.Dispose()
        $registry.Dispose()
    }

    It 'cannot be created outside a registry' {
        [AtlassianPS.JiraPS.Connection].GetConstructors() | Should -BeNullOrEmpty
    }

    It 'starts as a candidate at the supplied endpoint' {
        $candidate.State | Should -Be 'Candidate'
        $candidate.BaseUri.AbsoluteUri | Should -Be 'https://example.atlassian.net/jira'
        $candidate.SiteUri | Should -BeNullOrEmpty
    }

    It 'records only the shared deployment types' {
        foreach ($deploymentType in @('DataCenter', 'cloud', '', $null)) {
            { $candidate.SetValidationResult($deploymentType, 'user') } | Should -Throw
        }
        $candidate.DeploymentType | Should -BeNullOrEmpty

        foreach ($deploymentType in @('Cloud', 'Server', 'Data Center')) {
            $candidate.SetValidationResult($deploymentType, $null)

            $candidate.DeploymentType | Should -BeExactly $deploymentType
        }
    }

    It 'takes a discovered endpoint while it is a candidate' {
        $cloudId = '11111111-2222-3333-4444-555555555555'

        $candidate.SetEndpoint("https://api.atlassian.com/ex/jira/$cloudId/", 'https://example.atlassian.net/jira', $cloudId)

        $candidate.BaseUri.AbsoluteUri | Should -Be "https://api.atlassian.com/ex/jira/$cloudId"
        $candidate.SiteUri.AbsoluteUri | Should -Be 'https://example.atlassian.net/jira'
        $candidate.CloudId | Should -Be $cloudId
        { $candidate.SetEndpoint('https://another.example.com', 'https://user:secret@example.com', $null) } | Should -Throw
        $candidate.BaseUri.AbsoluteUri | Should -Be "https://api.atlassian.com/ex/jira/$cloudId"
    }

    It 'keeps showing the address the user named after discovery: <Case>' -ForEach @(
        @{ Case = 'Cloud API gateway'; BaseUri = 'https://api.atlassian.com/ex/jira/id'; SiteUri = 'https://example.atlassian.net/jira'; CloudId = 'id' }
        @{ Case = 'site behind a custom domain'; BaseUri = 'https://another.atlassian.net/jira'; SiteUri = 'https://example.atlassian.net/jira'; CloudId = $null }
        @{ Case = 'server that reports another address'; BaseUri = 'https://example.atlassian.net/jira'; SiteUri = 'https://production.example.com/jira'; CloudId = $null }
    ) {
        $candidate.SetEndpoint($BaseUri, $SiteUri, $CloudId)

        $candidate.Uri.AbsoluteUri | Should -Be 'https://example.atlassian.net/jira'
        "$candidate" | Should -Be 'test (https://example.atlassian.net/jira)'
        ($candidate | Format-Table | Out-String -Width 300) | Should -Match ' https://example\.atlassian\.net/jira '
    }

    It 'rejects a new endpoint after validation' {
        $candidate.SetValidationResult('Server', $null)

        { $candidate.SetEndpoint('https://another.example.com', $null, $null) } | Should -Throw '*before the validation result*'
    }

    It 'freezes its metadata once registered' {
        $candidate.SetValidationResult('Cloud', $null)
        $active = $registry.Register($candidate, $false)

        { $active.SetEndpoint('https://another.example.com', $null, $null) } | Should -Throw
        { $active.SetValidationResult('Server', 'another') } | Should -Throw
        { $active.BaseUri = [Uri]'https://another.example.com' } | Should -Throw
    }

    It 'clears headers and cookies even when callers retain the web session' {
        $session = $candidate.GetWebSession()
        $session.Headers['Authorization'] = 'Bearer sentinel'
        $session.Cookies.SetCookies($candidate.BaseUri, 'session=sentinel')

        $candidate.Dispose()

        $session.Headers.Count | Should -Be 0
        $session.Cookies.Count | Should -Be 0
    }

    It 'sends custom headers only to the authority of its original endpoint' {
        $routed = $registry.NewCandidate('routed', 'https://jira.example.com/jira', 'Anonymous', $null, $null, $null, @{ 'X-Route' = 'blue' })
        $routed.SetEndpoint('https://api.atlassian.com/ex/jira/1111/', 'https://jira.example.com/jira', '1111')

        $routed.GetRequestHeaders('https://JIRA.example.com:443/other/rest')['x-route'] | Should -Be 'blue'
        $routed.GetRequestHeaders('https://api.atlassian.com/ex/jira/1111/rest').Count | Should -Be 0
        $routed.GetRequestHeaders('http://jira.example.com/jira/rest').Count | Should -Be 0
        $routed.GetRequestHeaders('https://jira.example.com:8443/jira/rest').Count | Should -Be 0
        $routed.GetRequestHeaders('https://jira.example.com.evil.test/jira').Count | Should -Be 0
        { $routed.GetRequestHeaders('/jira/rest') } | Should -Throw '*absolute URI*'

        $routed.GetRequestHeaders('https://jira.example.com')['X-Route'] = 'changed'

        $routed.GetRequestHeaders('https://jira.example.com')['X-Route'] | Should -Be 'blue'

        $routed.Dispose()

        { $routed.GetRequestHeaders('https://jira.example.com') } | Should -Throw '*disconnected*'
    }

    It 'has no custom headers unless the candidate received some' {
        $candidate.GetRequestHeaders('https://example.atlassian.net/jira').Count | Should -Be 0
    }

    It 'builds the authorization header of each method' {
        $credential = [PSCredential]::new('user', (ConvertTo-SecureString 'password' -AsPlainText -Force))
        $basic = $registry.NewCandidate('basic', 'https://example.com', 'Credential', $null, $credential, $null, $null)
        $apiToken = $registry.NewCandidate('token', 'https://example.com', 'ApiToken', 'me@example.com', $null, 'secret', $null)
        $bearer = $registry.NewCandidate('bearer', 'https://example.com', 'PersonalAccessToken', $null, $null, 'secret', $null)

        $basic.GetAuthorizationHeader() | Should -Be ('Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('user:password')))
        $apiToken.GetAuthorizationHeader() | Should -Be ('Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('me@example.com:secret')))
        $bearer.GetAuthorizationHeader() | Should -Be 'Bearer secret'

        $bearer.Dispose()

        { $bearer.GetAuthorizationHeader() } | Should -Throw '*disconnected*'
        $basic.Dispose()
        $apiToken.Dispose()
    }
}

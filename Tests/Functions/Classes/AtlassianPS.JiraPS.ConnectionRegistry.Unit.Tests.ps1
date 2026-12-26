#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingConvertToSecureStringWithPlainText', '', Justification = 'Nonsecret unit-test token fixture.')]
param()

Describe 'AtlassianPS.JiraPS.ConnectionRegistry' -Tag Unit {
    BeforeAll {
        . "$PSScriptRoot/../../Helpers/TestTools.ps1"

        $script:moduleToTest = Initialize-TestEnvironment

        function Register-TestConnection {
            param(
                [String]$Name,

                [String]$Token = 'token',

                [String]$Username = 'test-user',

                [Switch]$Default
            )

            $candidate = $registry.NewCandidate($Name, 'https://jira.example.com', 'PersonalAccessToken', $null, $null, $Token, $null)
            $candidate.SetValidationResult('Server', $Username)
            $registry.Register($candidate, [bool]$Default)
        }
    }

    BeforeEach {
        $script:registry = [AtlassianPS.JiraPS.ConnectionRegistry]::new()
    }

    AfterEach {
        $registry.Dispose()
    }

    Context 'NewCandidate' {
        It 'accepts each authentication method with only its own inputs' {
            $credential = [PSCredential]::new('user', (ConvertTo-SecureString 'password' -AsPlainText -Force))
            $secureToken = ConvertTo-SecureString 'token' -AsPlainText -Force

            $registry.NewCandidate('a', 'https://jira.example.com', 'Credential', $null, $credential, $null, $null).Username | Should -Be 'user'
            $registry.NewCandidate('b', 'https://jira.example.com', 'ApiToken', 'me@example.com', $null, 'token', $null).Username | Should -Be 'me@example.com'
            $registry.NewCandidate('c', 'https://jira.example.com', 'PersonalAccessToken', $null, $null, $secureToken, $null).AuthenticationMode | Should -Be 'PersonalAccessToken'
            $registry.NewCandidate('d', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $null).GetAuthorizationHeader() | Should -BeNullOrEmpty
        }

        It 'rejects <Case> before any request' -ForEach @(
            @{ Case = 'an empty name'; Arguments = @('', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $null) }
            @{ Case = 'a relative URI'; Arguments = @('a', '/jira', 'Anonymous', $null, $null, $null, $null) }
            @{ Case = 'a non-HTTP URI'; Arguments = @('a', 'ftp://jira.example.com', 'Anonymous', $null, $null, $null, $null) }
            @{ Case = 'a URI with a query'; Arguments = @('a', 'https://jira.example.com?token=x', 'Anonymous', $null, $null, $null, $null) }
            @{ Case = 'an unknown method'; Arguments = @('a', 'https://jira.example.com', 'Cookie', $null, $null, $null, $null) }
            @{ Case = 'an empty credential'; Arguments = @('a', 'https://jira.example.com', 'Credential', $null, [PSCredential]::Empty, $null, $null) }
            @{ Case = 'an API token without email'; Arguments = @('a', 'https://jira.example.com', 'ApiToken', $null, $null, 'token', $null) }
            @{ Case = 'a blank token'; Arguments = @('a', 'https://jira.example.com', 'PersonalAccessToken', $null, $null, ' ', $null) }
            @{ Case = 'a token of another type'; Arguments = @('a', 'https://jira.example.com', 'PersonalAccessToken', $null, $null, 42, $null) }
            @{ Case = 'a second method'; Arguments = @('a', 'https://jira.example.com', 'PersonalAccessToken', 'me@example.com', $null, 'token', $null) }
            @{ Case = 'anonymous with a token'; Arguments = @('a', 'https://jira.example.com', 'Anonymous', $null, $null, 'token', $null) }
        ) {
            { $registry.NewCandidate.Invoke($Arguments) } | Should -Throw
        }

        It 'rejects a name in use for another endpoint regardless of case: <Uri>' -ForEach @(
            @{ Uri = 'https://other.example.com' }
            @{ Uri = 'http://jira.example.com' }
            @{ Uri = 'https://jira.example.com/jira' }
        ) {
            $work = Register-TestConnection work

            { $registry.NewCandidate('WORK', $Uri, 'Anonymous', $null, $null, $null, $null) } |
                Should -Throw "*named 'work' already exists for another endpoint or user*"
            $work.State | Should -Be 'Active'
        }

        It 'owns a copy of the token' {
            $secureToken = ConvertTo-SecureString 'token' -AsPlainText -Force
            $candidate = $registry.NewCandidate('work', 'https://jira.example.com', 'PersonalAccessToken', $null, $null, $secureToken, $null)
            $secureToken.Dispose()

            $candidate.GetAuthorizationHeader() | Should -Be 'Bearer token'
        }

        It 'owns a copy of the custom headers' {
            $headers = @{ 'X-Route' = 'blue' }
            $candidate = $registry.NewCandidate('work', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $headers)
            $headers['X-Route'] = 'changed'

            $candidate.GetRequestHeaders('https://jira.example.com/rest')['X-Route'] | Should -Be 'blue'
        }

        It 'rejects a header with <Case> without repeating the value' -ForEach @(
            @{ Case = 'Authorization in any case'; Headers = @{ 'aUtHoRiZaTiOn' = 'sentinel' } }
            @{ Case = 'a cookie'; Headers = @{ 'Cookie' = 'sentinel' } }
            @{ Case = 'an API key'; Headers = @{ 'X-API-Key' = 'sentinel' } }
            @{ Case = 'an auth token'; Headers = @{ 'X-Auth-Token' = 'sentinel' } }
            @{ Case = 'a client secret'; Headers = @{ 'CF-Access-Client-Secret' = 'sentinel' } }
            @{ Case = 'Host'; Headers = @{ 'HOST' = 'sentinel' } }
            @{ Case = 'a framing name'; Headers = @{ 'Content-Length' = 'sentinel' } }
            @{ Case = 'a line break in the name'; Headers = @{ "X-Route`r`nX-Other" = 'sentinel' } }
            @{ Case = 'an empty name'; Headers = @{ '' = 'sentinel' } }
            @{ Case = 'a line break in the value'; Headers = @{ 'X-Route' = "blue`r`nCookie: sentinel" } }
            @{ Case = 'a value that is not text'; Headers = @{ 'X-Route' = @('sentinel') } }
        ) {
            $failure = { $registry.NewCandidate('work', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $Headers) } |
                Should -Throw -PassThru

            $failure.Exception.InnerException | Should -BeOfType [ArgumentException]
            $failure.Exception.Message | Should -Not -Match 'sentinel'
        }

        It 'rejects a header supplied twice in different case' {
            $headers = [Hashtable]::new([StringComparer]::Ordinal)
            $headers['X-Route'] = 'blue'
            $headers['x-route'] = 'green'

            { $registry.NewCandidate('work', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $headers) } |
                Should -Throw '*more than once*'
        }
    }

    Context 'Register' {
        It 'requires product validation first' {
            $candidate = $registry.NewCandidate('work', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $null)

            { $registry.Register($candidate, $false) } | Should -Throw '*Validate the Jira endpoint*'
            $registry.List() | Should -BeNullOrEmpty
        }

        It 'keeps the first connection as default unless another asks for it' {
            $first = Register-TestConnection work
            $null = Register-TestConnection admin

            $registry.Default | Should -Be $first

            $third = Register-TestConnection third -Default

            $registry.Default | Should -Be $third
            $first.IsDefault | Should -BeFalse
            $third.IsDefault | Should -BeTrue
        }

        It 'replaces the connection when the same user signs in to the same endpoint again' {
            $old = Register-TestConnection work -Token old
            $null = Register-TestConnection admin

            $new = Register-TestConnection WORK -Token rotated

            $new.GetAuthorizationHeader() | Should -Be 'Bearer rotated'
            $old.State | Should -Be 'Disconnected'
            $registry.List().Name | Should -Be @('admin', 'WORK')
            $registry.Default | Should -Be $new
        }

        It 'leaves the default alone when the replaced connection was not the default' {
            $work = Register-TestConnection work
            $null = Register-TestConnection admin

            $null = Register-TestConnection admin

            $registry.Default | Should -Be $work
        }

        It 'recognizes the endpoint the user named when validation discovered another one' {
            foreach ($attempt in 1..2) {
                $candidate = $registry.NewCandidate('cloud', 'https://site.atlassian.net/', 'ApiToken', 'me@example.com', $null, 'token', $null)
                $candidate.SetEndpoint('https://api.atlassian.com/ex/jira/id', 'https://site.atlassian.net', 'id')
                $candidate.SetValidationResult('Cloud', 'account-id')
                $connection = $registry.Register($candidate, $false)
            }

            $registry.List() | Should -Be $connection
        }

        It 'keeps the connection when another user signs in under its name' {
            $work = Register-TestConnection work

            { Register-TestConnection work -Username other-user } | Should -Throw "*named 'work' already exists for another endpoint or user*"

            $registry.List() | Should -Be $work
            $work.State | Should -Be 'Active'
        }

        It 'replaces an anonymous connection only with an anonymous one' {
            $anonymous = $registry.NewCandidate('open', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $null)
            $anonymous.SetValidationResult('Server', $null)
            $null = $registry.Register($anonymous, $false)

            { Register-TestConnection open -Username $null } | Should -Throw '*already exists*'
            { Register-TestConnection open } | Should -Throw '*already exists*'

            $again = $registry.NewCandidate('open', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $null)
            $again.SetValidationResult('Server', $null)
            $registry.Register($again, $false) | Should -Be $again
            $anonymous.State | Should -Be 'Disconnected'
        }
    }

    Context 'Find, List and Resolve' {
        It 'finds by name regardless of case and lists in registration order' {
            $work = Register-TestConnection work
            $admin = Register-TestConnection admin

            $registry.Find('ADMIN') | Should -Be $admin
            $registry.Find('missing') | Should -BeNullOrEmpty
            $registry.List().Name | Should -Be @('work', 'admin')
            $work.State | Should -Be 'Active'
        }

        It 'rejects an empty name instead of matching every connection' {
            $null = Register-TestConnection work

            { $registry.Find('') } | Should -Throw
            { $registry.Find($null) } | Should -Throw
        }

        It 'resolves no connection to the default' {
            $work = Register-TestConnection work

            $registry.Resolve($null) | Should -Be $work
        }

        It 'fails when no default is selected' {
            { $registry.Resolve($null) } | Should -Throw '*No Jira connection is selected*'
        }
    }

    Context 'Select and Disconnect' {
        It 'selects another default' {
            $null = Register-TestConnection work
            $admin = Register-TestConnection admin

            $registry.Select($admin)

            $registry.Default | Should -Be $admin
        }

        It 'clears the default without promoting another connection' {
            $work = Register-TestConnection work
            $null = Register-TestConnection admin

            $registry.Disconnect($work)

            $work.State | Should -Be 'Disconnected'
            $registry.Default | Should -BeNullOrEmpty
            $registry.List().Name | Should -Be 'admin'
            { $registry.Resolve($work) } | Should -Throw "*'work' is disconnected*"

            $next = Register-TestConnection next

            $registry.Default | Should -Be $next
        }

        It 'treats disposing a connection as disconnecting it' {
            $work = Register-TestConnection work

            $work.Dispose()

            $registry.List() | Should -BeNullOrEmpty
            $registry.Default | Should -BeNullOrEmpty
        }
    }
}

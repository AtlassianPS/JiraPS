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

    Describe 'Resolve-JiraEndpoint' -Tag Unit {
        It 'discovers the normal Cloud site with the supplied headers and without passing authentication' {
            Mock Invoke-JiraRequest { [PSCustomObject]@{ cloudId = '11111111-1111-1111-1111-111111111111' } }
            $result = Resolve-JiraEndpoint -Uri https://site.atlassian.net -ApiToken -Headers @{ 'X-Route' = 'blue' }

            $result.BaseUri.AbsoluteUri | Should -Be 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111'
            $result.SiteUri.AbsoluteUri | Should -Be 'https://site.atlassian.net/'
            Should -Invoke Invoke-JiraRequest -Exactly 1 -ParameterFilter {
                $Discovery -and "$Uri" -eq 'https://site.atlassian.net/_edge/tenant_info' -and
                $Headers.Count -eq 1 -and $Headers['X-Route'] -eq 'blue' -and -not $PSBoundParameters.ContainsKey('Credential') -and
                -not $PSBoundParameters.ContainsKey('ApiToken') -and -not $PSBoundParameters.ContainsKey('RequestContext')
            }
        }

        It 'rejects missing or malformed discovery identities' -ForEach @(
            @{ CloudId = $null }
            @{ CloudId = 'not-a-guid' }
            @{ CloudId = '00000000-0000-0000-0000-000000000000' }
            @{ CloudId = 'https://foreign.example.com' }
        ) {
            Mock Invoke-JiraRequest { [PSCustomObject]@{ cloudId = $CloudId } }

            { Resolve-JiraEndpoint -Uri https://site.atlassian.net -ApiToken } | Should -Throw -ExpectedMessage '*discovery failed*'
        }

        It 'fails closed when discovery fails' {
            Mock Invoke-JiraRequest { throw 'Non-JSON or redirected response.' }

            { Resolve-JiraEndpoint -Uri https://site.atlassian.net -ApiToken } | Should -Throw -ExpectedMessage '*discovery failed*'
        }

        It 'reports <Reason> as <Outcome> before the generic error' -ForEach @(
            @{ Reason = 'a timeout'; Outcome = 'no response'; ErrorId = 'WebCmdletWebResponseException'; Exception = [Net.WebException]::new('sentinel-exception', [Net.WebExceptionStatus]::Timeout) }
            @{ Reason = 'a canceled request'; Outcome = 'no response'; ErrorId = 'WebCmdletWebResponseException'; Exception = [Threading.Tasks.TaskCanceledException]::new('sentinel-exception') }
            @{ Reason = 'a redirect in Windows PowerShell'; Outcome = 'redirected'; ErrorId = 'MaximumRedirectExceeded'; Exception = [InvalidOperationException]::new('sentinel-exception') }
        ) {
            $failure = [Management.Automation.ErrorRecord]::new($Exception, $ErrorId, 'InvalidOperation', $null)
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' { throw $failure }

            $records = & {
                $VerbosePreference = 'Continue'
                try { Resolve-JiraEndpoint -Uri https://site.atlassian.net -ApiToken -Headers @{ 'X-Route' = 'sentinel-route' } }
                catch { $_ }
            } 4>&1

            $records.Count | Should -Be 2
            $records[0].Message | Should -Match "Get https://site\.atlassian\.net/_edge/tenant_info: $Outcome in \d+ ms$"
            $records[1].Exception.Message | Should -Match '^Jira Cloud discovery failed'
            $records | Out-String | Should -Not -Match 'sentinel'
        }

        It 'fails on a redirecting site without following it' {
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' {
                [PSCustomObject]@{
                    StatusCode = 302
                    Headers    = @{ Location = 'https://jira.acme.example/_edge/tenant_info'; 'Content-Type' = 'text/html' }
                    Content    = ''
                }
            }

            { Resolve-JiraEndpoint -Uri https://site.atlassian.net -ApiToken } | Should -Throw -ExpectedMessage '*does not follow redirects*'
            Should -Invoke 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -Exactly 1 -ParameterFilter {
                $Uri.Host -eq 'site.atlassian.net' -and $MaximumRedirection -eq 0 -and -not $Headers.Authorization -and -not $Credential
            }
        }

        It 'discovers a custom domain like any other Cloud site' {
            Mock Invoke-JiraRequest { [PSCustomObject]@{ cloudId = '11111111-1111-1111-1111-111111111111' } }
            $result = Resolve-JiraEndpoint -Uri https://jira.acme.example -ApiToken

            $result.BaseUri.AbsoluteUri | Should -Be 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111'
            $result.SiteUri.AbsoluteUri | Should -Be 'https://jira.acme.example/'
            Should -Invoke Invoke-JiraRequest -Exactly 1 -ParameterFilter { $Discovery -and "$Uri" -eq 'https://jira.acme.example/_edge/tenant_info' }
        }

        It 'names the Data Center sign-in when a site has no cloudId' {
            Mock Invoke-JiraRequest { throw 'Expected a successful JSON discovery response.' }

            { Resolve-JiraEndpoint -Uri https://jira.example.com -ApiToken } | Should -Throw -ExpectedMessage '*For Jira Data Center, use -PersonalAccessToken.'
        }

        It 'accepts an explicit gateway without discovery' {
            Mock Invoke-JiraRequest { throw 'Discovery must not run.' }
            $result = Resolve-JiraEndpoint -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -ApiToken

            $result.CloudId | Should -Be '11111111-1111-1111-1111-111111111111'
            Should -Invoke Invoke-JiraRequest -Times 0
        }

        It 'requires HTTPS for Cloud and permits explicit local Data Center HTTP' {
            { Resolve-JiraEndpoint -Uri http://site.atlassian.net } | Should -Throw '*requires HTTPS*'
            { Resolve-JiraEndpoint -Uri http://jira.acme.example -ApiToken } | Should -Throw '*requires HTTPS*'
            (Resolve-JiraEndpoint -Uri http://localhost:2990/jira).BaseUri.AbsoluteUri | Should -Be 'http://localhost:2990/jira'
        }
    }
}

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
            Mock Invoke-JiraRequest { [PSCustomObject]@{ cloudId = '11111111-1111-1111-1111-111111111111'; ResponseUri = $Uri } }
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
            Mock Invoke-JiraRequest { [PSCustomObject]@{ cloudId = $CloudId; ResponseUri = $Uri } }

            { Resolve-JiraEndpoint -Uri https://site.atlassian.net -ApiToken } | Should -Throw -ExpectedMessage '*discovery failed*'
        }

        It 'fails closed when discovery fails' {
            Mock Invoke-JiraRequest { throw 'Non-JSON response.' }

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

        It 'uses the address that answered a redirect as the site in <Edition>' -ForEach @(
            @{ Edition = 'Windows PowerShell'; BaseResponse = @{ ResponseUri = [Uri]'https://home.acme.example/_edge/tenant_info' } }
            @{ Edition = 'PowerShell 7'; BaseResponse = @{ RequestMessage = @{ RequestUri = [Uri]'https://home.acme.example/_edge/tenant_info' } } }
        ) {
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' {
                [PSCustomObject]@{
                    StatusCode   = 200
                    Headers      = @{ 'Content-Type' = 'application/json' }
                    Content      = '{"cloudId":"11111111-1111-1111-1111-111111111111","ResponseUri":"https://foreign.example.com"}'
                    BaseResponse = $BaseResponse
                }
            }
            $result = Resolve-JiraEndpoint -Uri https://jira.acme.example -ApiToken

            $result.BaseUri.AbsoluteUri | Should -Be 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111'
            $result.SiteUri.AbsoluteUri | Should -Be 'https://home.acme.example/'
            Should -Invoke 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -Exactly 1 -ParameterFilter {
                "$Uri" -eq 'https://jira.acme.example/_edge/tenant_info' -and
                $MaximumRedirection -eq 1
            }
        }

        It 'rejects a redirect to <Target>' -ForEach @(
            @{ Target = 'an address without HTTPS in Windows PowerShell'; ContentType = 'application/json'; BaseResponse = @{ ResponseUri = [Uri]'http://home.acme.example/_edge/tenant_info' } }
            @{ Target = 'an address without HTTPS in PowerShell 7'; ContentType = 'application/json'; BaseResponse = @{ RequestMessage = @{ RequestUri = [Uri]'http://home.acme.example/_edge/tenant_info' } } }
            @{ Target = 'a Jira below a path of a shared host'; ContentType = 'application/json'; BaseResponse = @{ ResponseUri = [Uri]'https://shared.example.com/cloud/_edge/tenant_info' } }
            @{ Target = 'a Jira that a query selects on a shared host'; ContentType = 'application/json'; BaseResponse = @{ ResponseUri = [Uri]'https://shared.example.com/_edge/tenant_info?tenant=blue' } }
            @{ Target = 'an unknown address'; ContentType = 'application/json'; BaseResponse = @{} }
            @{ Target = 'a web page'; ContentType = 'text/html'; BaseResponse = @{ ResponseUri = [Uri]'https://login.example.com/' } }
        ) {
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' {
                [PSCustomObject]@{
                    StatusCode   = 200
                    Headers      = @{ 'Content-Type' = $ContentType }
                    Content      = '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
                    BaseResponse = $BaseResponse
                }
            }

            { Resolve-JiraEndpoint -Uri https://jira.acme.example -ApiToken } | Should -Throw -ExpectedMessage '*discovery failed*'
            Should -Invoke 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -Exactly 1
        }

        It 'discovers a custom domain like any other Cloud site' {
            Mock Invoke-JiraRequest { [PSCustomObject]@{ cloudId = '11111111-1111-1111-1111-111111111111'; ResponseUri = $Uri } }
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

#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "Write-JiraResponseHeaderLog" -Tag 'Unit' {
        BeforeEach {
            $script:JiraResponseHeaderLogConfiguration = $null
        }

        BeforeAll {
            Mock Test-JiraResponseHeaderMatch -ModuleName 'JiraPS' { $true }
        }

        It "returns silently when InputObject is null" {
            $script:JiraResponseHeaderLogConfiguration = [PSCustomObject]@{ Mode = 'Wildcard' }

            $output = Write-JiraResponseHeaderLog -InputObject $null -Debug 5>&1

            $output | Should -BeNullOrEmpty
        }

        It "returns silently when InputObject has no Headers property" {
            $script:JiraResponseHeaderLogConfiguration = [PSCustomObject]@{ Mode = 'Wildcard' }
            $response = [PSCustomObject]@{ StatusCode = 200 }

            $output = Write-JiraResponseHeaderLog -InputObject $response -Debug 5>&1

            $output | Should -BeNullOrEmpty
        }

        It "returns silently when no configuration is set" {
            $response = [PSCustomObject]@{
                Headers = @{ 'X-AREQUESTID' = 'request-123' }
            }

            $output = Write-JiraResponseHeaderLog -InputObject $response -Debug 5>&1

            $output | Should -BeNullOrEmpty
        }

        It "writes a debug message containing matched headers" {
            $script:JiraResponseHeaderLogConfiguration = [PSCustomObject]@{ Mode = 'Wildcard' }
            Mock Test-JiraResponseHeaderMatch -ModuleName 'JiraPS' { $Name -like 'X-A*' }

            $response = [PSCustomObject]@{
                Headers = @{
                    'X-AREQUESTID' = 'request-123'
                    'Server'       = 'jira-server-header'
                }
            }

            $output = Write-JiraResponseHeaderLog -InputObject $response -Debug 5>&1 | Out-String

            $output | Should -BeLike '*X-AREQUESTID*request-123*'
            $output | Should -Not -BeLike '*jira-server-header*'
        }

        It "always suppresses cookie and authorization headers regardless of matcher" {
            $script:JiraResponseHeaderLogConfiguration = [PSCustomObject]@{ Mode = 'Wildcard' }
            $response = [PSCustomObject]@{
                Headers = @{
                    'Set-Cookie'          = 'sid=cookie-secret'
                    'Set-Cookie2'         = 'session=cookie2-secret'
                    'Authorization'       = 'Bearer auth-secret'
                    'Proxy-Authorization' = 'Basic proxy-secret'
                    'X-ANODEID'           = 'node-1'
                }
            }

            $output = Write-JiraResponseHeaderLog -InputObject $response -Debug 5>&1 | Out-String

            $output | Should -BeLike '*X-ANODEID*node-1*'
            $output | Should -Not -Match 'cookie-secret|cookie2-secret|auth-secret|proxy-secret'
        }

        It "flattens IEnumerable[string] header values into a comma-separated list" {
            $script:JiraResponseHeaderLogConfiguration = [PSCustomObject]@{ Mode = 'Wildcard' }
            $response = [PSCustomObject]@{
                Headers = @{
                    'X-AREQUESTID' = @('request-123', 'request-456')
                }
            }

            $output = Write-JiraResponseHeaderLog -InputObject $response -Debug 5>&1 | Out-String

            $output | Should -BeLike '*request-123, request-456*'
        }
    }
}

#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Get-JiraConnection' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:moduleToTest = Initialize-TestEnvironment
        }

        BeforeEach {
            $script:previousDefault = Get-JiraConnection -Default
            Mock Invoke-JiraRequest {
                if ($Uri -eq '/rest/api/2/serverInfo') {
                    return [PSCustomObject]@{
                        version        = '11.0'
                        deploymentType = 'Server'
                    }
                }
                if ($Uri -eq '/rest/api/2/myself') { return [PSCustomObject]@{ name = 'validated-user' } }
                throw 'Unexpected validation request.'
            }
        }

        AfterEach {
            Get-JiraConnection | Where-Object Name -Like 'contract-*' | Disconnect-Jira
            if ($script:previousDefault -and $script:previousDefault.State -eq 'Active') {
                $script:previousDefault | Select-JiraConnection | Out-Null
            }
        }

        It 'lists Jira connections and finds one by name regardless of case' {
            $connection = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous

            (Get-JiraConnection CONTRACT-FIRST).InstanceId | Should -Be $connection.InstanceId
            (Get-JiraConnection).InstanceId | Should -Contain $connection.InstanceId
        }

        It 'reports a missing name' {
            $result = Get-JiraConnection contract-missing -ErrorVariable lookupError -ErrorAction SilentlyContinue

            $result | Should -BeNullOrEmpty
            $lookupError[0].FullyQualifiedErrorId | Should -Be 'JiraConnection.NotFound,Get-JiraConnection'
            $lookupError[0].Exception.Message | Should -Be "No Jira connection is named 'contract-missing'."
        }

        It 'rejects an empty name' {
            { Get-JiraConnection -Name '' } | Should -Throw -ErrorId 'ParameterArgumentValidationError,Get-JiraConnection'
        }
    }
}

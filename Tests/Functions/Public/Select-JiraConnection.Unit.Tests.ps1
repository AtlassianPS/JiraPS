#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Select-JiraConnection' -Tag Unit {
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

        It 'selects using pipeline input, positional objects and names' {
            $connection = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous
            $connection | Select-JiraConnection | Out-Null

            (Get-JiraConnection -Default).InstanceId | Should -Be $connection.InstanceId
            $previousDefault | Select-JiraConnection | Out-Null
            Select-JiraConnection $connection | Out-Null

            (Get-JiraConnection -Default).InstanceId | Should -Be $connection.InstanceId
            $previousDefault | Select-JiraConnection | Out-Null
            Select-JiraConnection contract-first | Out-Null

            (Get-JiraConnection -Default).InstanceId | Should -Be $connection.InstanceId
        }

        It 'reports a missing name and keeps the default' {
            $result = Select-JiraConnection contract-missing -ErrorVariable selectError -ErrorAction SilentlyContinue

            $result | Should -BeNullOrEmpty
            $selectError[0].Exception.Message | Should -Be "No Jira connection is named 'contract-missing'."
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
        }

        It 'selects a name passed with -Connection or through the pipeline' {
            $connection = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous

            (Select-JiraConnection -Connection contract-first).InstanceId | Should -Be $connection.InstanceId
            (Get-JiraConnection -Default).InstanceId | Should -Be $connection.InstanceId

            Select-JiraConnection -Connection $previousDefault | Out-Null
            'contract-first' | Select-JiraConnection | Out-Null
            (Get-JiraConnection -Default).InstanceId | Should -Be $connection.InstanceId
        }

        It 'rejects a missing name and null passed as a connection and keeps the default' {
            { Select-JiraConnection -Connection contract-missing } | Should -Throw -ExpectedMessage "*No Jira connection is named 'contract-missing'.*"
            { Select-JiraConnection -Connection $null } | Should -Throw -ErrorId 'JiraConnection.Null,Select-JiraConnection'
            { $null | Select-JiraConnection } | Should -Throw -ErrorId 'JiraConnection.Null,Select-JiraConnection'

            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
        }

        It 'rejects a disconnected connection' {
            $connection = Connect-Jira -Name contract-gone -Uri https://jira.example.com -Anonymous
            $connection | Disconnect-Jira

            { $connection | Select-JiraConnection } |
                Should -Throw -ExpectedMessage "The Jira connection 'contract-gone' is disconnected. Connect again." -ErrorId 'JiraConnection.Resolve,Select-JiraConnection'
        }
    }
}

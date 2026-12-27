#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Disconnect-Jira' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:moduleToTest = Initialize-TestEnvironment
        }

        BeforeEach {
            $script:previousDefault = Get-JiraConnection -Default
            $script:JiraCache = @{}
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
            # A wildcard default would bind Connection before the cleanup pipeline can supply it.
            $PSDefaultParameterValues = @{}
            Get-JiraConnection | Where-Object Name -Like 'contract-*' | Disconnect-Jira
            if ($script:previousDefault -and $script:previousDefault.State -eq 'Active') {
                $script:previousDefault | Select-JiraConnection | Out-Null
            }
        }

        It 'disconnects only the current Jira default without promoting another' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous
            $second = Connect-Jira -Name contract-second -Uri https://jira.example.com -Anonymous -Default
            $firstKey = "$($first.InstanceId):https://jira.example.com/rest/api/2/field:Fields"
            $secondKey = "$($second.InstanceId):https://jira.example.com/rest/api/2/field:Fields"
            $secondTypesKey = "$($second.InstanceId):https://jira.example.com/rest/api/2/issuetype:IssueTypes"
            foreach ($key in @($firstKey, $secondKey, $secondTypesKey)) {
                Set-JiraCachedResponse -CacheKey $key -Response @('cached')
            }
            Disconnect-Jira

            $first.State | Should -Be 'Active'
            $second.State | Should -Be 'Disconnected'
            Get-JiraConnection -Default | Should -BeNullOrEmpty
            $script:JiraCache.Keys | Should -Be @($firstKey)

            $third = Connect-Jira -Name contract-third -Uri https://jira.example.com -Anonymous
            (Get-JiraConnection -Default).InstanceId | Should -Be $third.InstanceId
        }

        It 'disconnects by positional name or object' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous
            $second = Connect-Jira -Name contract-second -Uri https://jira.example.com -Anonymous

            Disconnect-Jira contract-first
            Disconnect-Jira $second

            $first.State | Should -Be 'Disconnected'
            $second.State | Should -Be 'Disconnected'
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
        }

        It 'reports a missing name without disconnecting the default' {
            Disconnect-Jira contract-missing -ErrorVariable disconnectError -ErrorAction SilentlyContinue

            $disconnectError[0].Exception.Message | Should -Be "No Jira connection is named 'contract-missing'."
            $previousDefault.State | Should -Be 'Active'
        }

        It 'disconnects a name passed with -Connection or through the pipeline' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous
            $second = Connect-Jira -Name contract-second -Uri https://jira.example.com -Anonymous

            Disconnect-Jira -Connection contract-first
            'contract-second' | Disconnect-Jira

            $first.State | Should -Be 'Disconnected'
            $second.State | Should -Be 'Disconnected'
            $previousDefault.State | Should -Be 'Active'
        }

        It 'disconnects nothing for empty or null input' {
            @() | Disconnect-Jira
            { $null | Disconnect-Jira } | Should -Throw -ErrorId 'JiraConnection.Null,Disconnect-Jira'
            { Disconnect-Jira -Connection $null } | Should -Throw -ErrorId 'JiraConnection.Null,Disconnect-Jira'

            $previousDefault.State | Should -Be 'Active'
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
        }

        It 'stops instead of disconnecting the default when the default parameter value is <Case>' -ForEach @(
            @{ Case = 'a missing name'; Value = 'contract-missing'; Message = "*No Jira connection is named 'contract-missing'.*" }
            @{ Case = 'null'; Value = $null; Message = 'Connection is null.*' }
        ) {
            $PSDefaultParameterValues = @{ '*-Jira*:Connection' = $Value }

            { Disconnect-Jira } | Should -Throw -ExpectedMessage $Message

            $previousDefault.State | Should -Be 'Active'
        }

        It 'disconnects the connection named by a default parameter value' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous
            $PSDefaultParameterValues = @{ '*-Jira*:Connection' = 'contract-first' }

            Disconnect-Jira

            $first.State | Should -Be 'Disconnected'
            $previousDefault.State | Should -Be 'Active'
        }

        It 'prefers a positional name or object over a default parameter value' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous
            $second = Connect-Jira -Name contract-second -Uri https://jira.example.com -Anonymous
            $PSDefaultParameterValues = @{ '*-Jira*:Connection' = 'contract-missing' }

            Disconnect-Jira contract-first
            Disconnect-Jira $second

            $first.State | Should -Be 'Disconnected'
            $second.State | Should -Be 'Disconnected'
            $previousDefault.State | Should -Be 'Active'
        }

        It 'rejects an explicitly false All switch without disconnecting anything' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous

            { Disconnect-Jira -All:$false } | Should -Throw
            $first.State | Should -Be 'Active'
        }

        It 'honors WhatIf without invalidating the handle' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous
            $cacheKey = "$($first.InstanceId):https://jira.example.com/rest/api/2/field:Fields"
            Set-JiraCachedResponse -CacheKey $cacheKey -Response @('cached')
            $first | Disconnect-Jira -WhatIf

            $first.State | Should -Be 'Active'
            $script:JiraCache.ContainsKey($cacheKey) | Should -BeTrue
        }

        It 'disconnects every Jira connection with All, and does nothing when none remain' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -Anonymous

            Disconnect-Jira -All
            Disconnect-Jira -All

            $first.State | Should -Be 'Disconnected'
            Get-JiraConnection | Should -BeNullOrEmpty
            $null = New-TestJiraConnection -Name '__unit-fixture'
        }
    }
}

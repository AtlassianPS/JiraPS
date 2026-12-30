#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Remove-JiraVersion' -Tag 'Unit' {
        BeforeEach {
            Mock Get-JiraVersion -ModuleName JiraPS {
                [AtlassianPS.JiraPS.Version]@{
                    Id      = $Version.Id
                    Name    = 'Orchard release'
                    RestUrl = "https://jira.example.test/jira/rest/api/2/version/$($Version.Id)"
                }
            }
            Mock Invoke-JiraRequest -ModuleName JiraPS { throw 'Unexpected Jira request' }
            Mock Invoke-JiraRequest -ModuleName JiraPS -ParameterFilter {
                $Method -eq 'DELETE' -and $Uri -like 'https://jira.example.test/jira/rest/api/2/version/*'
            } { [PSCustomObject]@{ deleted = $true } }
        }

        It 'resolves an array of numeric and typed versions and deletes without output' {
            $versions = @(941, [AtlassianPS.JiraPS.Version]@{ Id = 942 })

            $result = @(Remove-JiraVersion -Version $versions -Confirm:$false)

            $result | Should -HaveCount 0
            Should -Invoke Get-JiraVersion -ModuleName JiraPS -Exactly 2
            foreach ($targetId in 941, 942) {
                Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                    $Method -eq 'DELETE' -and $Uri -eq "https://jira.example.test/jira/rest/api/2/version/$targetId"
                }
            }
        }

        It 'accepts a typed version from the pipeline' {
            [AtlassianPS.JiraPS.Version]@{ Id = 941 } | Remove-JiraVersion -Confirm:$false

            Should -Invoke Get-JiraVersion -ModuleName JiraPS -Exactly 1
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter { $Method -eq 'DELETE' }
        }

        It 'declares high confirmation impact' {
            $binding = (Get-Command Remove-JiraVersion).ScriptBlock.Attributes |
                Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }
            $binding.ConfirmImpact | Should -Be 'High'
        }

        It 'rejects a name-only version before deleting' {
            $version = [AtlassianPS.JiraPS.Version]@{ Name = 'Orchard release' }
            { Remove-JiraVersion -Version $version -Confirm:$false -ErrorAction Stop } |
                Should -Throw -ExpectedMessage '*version ID*'
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
        }

        It 'rejects the whole batch before deleting a valid first version' {
            $ErrorActionPreference = 'Continue'
            { Remove-JiraVersion -Version 941, 'No ID' -Confirm:$false } |
                Should -Throw -ErrorId 'ParameterValue.VersionIdRequired*'
            Should -Invoke Get-JiraVersion -Exactly 0
            Should -Invoke Invoke-JiraRequest -Exactly 0
        }

        It 'does not delete with WhatIf' {
            Remove-JiraVersion -Version 941 -WhatIf
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
        }
    }
}

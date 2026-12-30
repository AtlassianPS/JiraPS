#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Get-JiraVersion' -Tag 'Unit' {
        BeforeEach {
            Mock Invoke-JiraRequest -ModuleName JiraPS { throw 'Unexpected Jira request' }
        }

        It 'fetches a numeric ID through the Id alias and a typed version through the pipeline' {
            Mock Invoke-JiraRequest -ModuleName JiraPS -ParameterFilter {
                $Method -eq 'GET' -and $Uri -in '/rest/api/2/version/641', '/rest/api/2/version/642'
            } {
                [PSCustomObject]@{
                    id        = $Uri.OriginalString.Split('/')[-1]
                    name      = 'Harbor release'
                    self      = "https://jira.example.test$Uri"
                    projectId = 381
                }
            }

            $byId = Get-JiraVersion -Id 641
            $byPipeline = [AtlassianPS.JiraPS.Version]@{ Id = 642 } | Get-JiraVersion

            $byId | Should -BeOfType ([AtlassianPS.JiraPS.Version])
            $byId.Id | Should -Be 641
            $byId.Project | Should -Be 381
            $byPipeline | Should -BeOfType ([AtlassianPS.JiraPS.Version])
            $byPipeline.Id | Should -Be 642
        }

        It 'rejects a name-only version with guidance before issuing a request' {
            $version = [AtlassianPS.JiraPS.Version]@{ Name = 'Harbor release' }
            { Get-JiraVersion -Version $version -ErrorAction Stop } |
                Should -Throw -ExpectedMessage '*Use -Project and -Name*'
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
        }

        It 'pages the resolved project endpoint with the requested sort and page size' {
            Mock Get-JiraProject -ModuleName JiraPS { [AtlassianPS.JiraPS.Project]@{ Key = 'HARBOR' } }
            Mock Invoke-JiraRequest -ModuleName JiraPS -ParameterFilter {
                $Method -eq 'GET' -and $Uri -eq '/rest/api/2/project/HARBOR/version'
            } { [AtlassianPS.JiraPS.Version]@{ Id = 641; Name = 'Harbor release' } }

            $result = Get-JiraVersion -Project 'HARBOR' -Sort 'name' -PageSize 7

            $result | Should -BeOfType ([AtlassianPS.JiraPS.Version])
            $result.Id | Should -Be 641
            Should -Invoke Get-JiraProject -ModuleName JiraPS -Exactly 1
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                $Method -eq 'GET' -and $Uri -eq '/rest/api/2/project/HARBOR/version' -and
                $Paging -and $OutputType -eq 'JiraVersion' -and
                $GetParameter.orderBy -eq 'name' -and $GetParameter.maxResults -eq 7
            }
        }

        It 'filters once per version and applies total, skip and first across piped projects' {
            $projects = @(
                [AtlassianPS.JiraPS.Project]@{ Id = 381; Key = 'HARBOR' }
                [AtlassianPS.JiraPS.Project]@{ Id = 382; Key = 'PIER' }
            )
            Mock Get-JiraProject -ModuleName JiraPS { $Project }
            Mock Invoke-JiraRequest -ModuleName JiraPS -ParameterFilter {
                $Method -eq 'GET' -and $Uri -eq '/rest/api/2/project/HARBOR/version'
            } {
                [AtlassianPS.JiraPS.Version]@{ Id = 641; Name = 'Harbor beta' }
                [AtlassianPS.JiraPS.Version]@{ Id = 642; Name = 'Harbor stable' }
            }
            Mock Invoke-JiraRequest -ModuleName JiraPS -ParameterFilter {
                $Method -eq 'GET' -and $Uri -eq '/rest/api/2/project/PIER/version'
            } {
                [AtlassianPS.JiraPS.Version]@{ Id = 643; Name = 'Pier beta' }
                [AtlassianPS.JiraPS.Version]@{ Id = 644; Name = 'Pier beta preview' }
            }

            $result = @($projects | Get-JiraVersion -Name 'Harbor b*', '*beta*' -Skip 1 -First 1 -IncludeTotalCount)

            $result | Should -HaveCount 2
            $result[0] | Should -Be 3
            $result[1].Id | Should -Be 643
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 2
        }
    }
}

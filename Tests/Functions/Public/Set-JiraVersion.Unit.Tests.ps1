#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Set-JiraVersion' -Tag 'Unit' {
        BeforeEach {
            Mock Get-JiraVersion -ModuleName JiraPS {
                [AtlassianPS.JiraPS.Version]@{
                    Id      = $Version.Id
                    Name    = 'Granite release'
                    RestUrl = "https://jira.example.test/jira/rest/api/2/version/$($Version.Id)"
                }
            }
            Mock Get-JiraProject -ModuleName JiraPS { throw 'Unexpected project lookup' }
            Mock Invoke-JiraRequest -ModuleName JiraPS { throw 'Unexpected Jira request' }
            Mock Invoke-JiraRequest -ModuleName JiraPS -ParameterFilter {
                $Method -eq 'PUT' -and $Uri -like 'https://jira.example.test/jira/rest/api/2/version/*'
            } {
                [PSCustomObject]@{ id = $Uri.Segments[-1]; name = 'Granite revised'; self = [string]$Uri }
            }
        }

        It 'resolves a numeric ID and sends only the bound changes to the returned URI' {
            $parameters = @{
                Version     = 841
                Description = ''
                Archived    = $false
                Released    = $false
                StartDate   = [DateTime]::new(2027, 4, 5, 13, 0, 0)
                ReleaseDate = [DateTime]::new(2027, 5, 6, 18, 0, 0)
            }

            $result = Set-JiraVersion @parameters

            $result | Should -BeOfType ([AtlassianPS.JiraPS.Version])
            $result.Name | Should -Be 'Granite revised'
            Should -Invoke Get-JiraVersion -ModuleName JiraPS -Exactly 1
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                $payload = ConvertFrom-Json -InputObject $Body
                $Method -eq 'PUT' -and $Uri -eq 'https://jira.example.test/jira/rest/api/2/version/841' -and
                @($payload.PSObject.Properties.Name).Count -eq 5 -and
                $payload.description -ceq '' -and $payload.archived -is [bool] -and -not $payload.archived -and
                $payload.released -is [bool] -and -not $payload.released -and
                $payload.startDate -ceq '2027-04-05' -and $payload.releaseDate -ceq '2027-05-06'
            }
        }

        It 'accepts a version array and uses the supplied project ID without a lookup' {
            $versions = @(841, [AtlassianPS.JiraPS.Version]@{ Id = 842 })

            $result = @(Set-JiraVersion -Version $versions -Project 581)

            $result | Should -HaveCount 2
            $result.Id | Should -Be @('841', '842')
            Should -Invoke Get-JiraVersion -ModuleName JiraPS -Exactly 2
            Should -Invoke Get-JiraProject -ModuleName JiraPS -Exactly 0
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 2 -ParameterFilter {
                $payload = ConvertFrom-Json -InputObject $Body
                $payload.projectId -eq 581 -and @($payload.PSObject.Properties.Name).Count -eq 1
            }
        }

        It 'accepts a piped version and resolves a project key to an ID' {
            Mock Get-JiraProject -ModuleName JiraPS { [AtlassianPS.JiraPS.Project]@{ Id = 582; Key = 'GRANITE' } }

            [AtlassianPS.JiraPS.Version]@{ Id = 841 } | Set-JiraVersion -Project 'GRANITE' | Out-Null

            Should -Invoke Get-JiraProject -ModuleName JiraPS -Exactly 1
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                $payload = ConvertFrom-Json -InputObject $Body
                $payload.projectId -eq 582 -and @($payload.PSObject.Properties.Name).Count -eq 1
            }
        }

        It 'rejects a name-only version before writing' {
            $version = [AtlassianPS.JiraPS.Version]@{ Name = 'Granite release' }
            { Set-JiraVersion -Version $version -Name 'Granite revised' -ErrorAction Stop } |
                Should -Throw -ExpectedMessage '*version ID*'
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
        }

        It 'rejects the whole batch before updating a valid first version' {
            $ErrorActionPreference = 'Continue'
            { Set-JiraVersion -Version 841, 'No ID' -Archived $true } |
                Should -Throw -ErrorId 'ParameterValue.VersionIdRequired*'
            Should -Invoke Get-JiraVersion -Exactly 0
            Should -Invoke Invoke-JiraRequest -Exactly 0
        }

        It 'does not put with WhatIf' {
            Set-JiraVersion -Version 841 -Name 'Granite revised' -WhatIf
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
        }
    }
}

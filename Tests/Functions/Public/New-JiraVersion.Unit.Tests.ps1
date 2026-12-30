#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'New-JiraVersion' -Tag 'Unit' {
        BeforeEach {
            Mock Invoke-JiraRequest -ModuleName JiraPS { throw 'Unexpected Jira request' }
            Mock Invoke-JiraRequest -ModuleName JiraPS -ParameterFilter {
                $Method -eq 'POST' -and $Uri -eq '/rest/api/2/version'
            } {
                [PSCustomObject]@{
                    id   = '741'
                    name = 'Maple release'
                    self = 'https://jira.example.test/rest/api/2/version/741'
                }
            }
        }

        It 'posts a project key and omits optional fields by default' {
            $result = New-JiraVersion -Project 'MAPLE' -Name 'Maple release'

            $result | Should -BeOfType ([AtlassianPS.JiraPS.Version])
            $result.Id | Should -Be 741
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                $payload = ConvertFrom-Json -InputObject $Body
                $payload.name -ceq 'Maple release' -and $payload.project -ceq 'MAPLE' -and
                @($payload.PSObject.Properties.Name).Count -eq 2
            }
        }

        It 'sends a project ID from <Description> with false flags, an empty description and date-only values' -ForEach @(
            @{ Description = 'a number'; Typed = $false }
            @{ Description = 'a typed project'; Typed = $true }
        ) {
            $project = if ($Typed) { [AtlassianPS.JiraPS.Project]@{ Id = 481; Key = 'MAPLE' } } else { 481 }
            $parameters = @{
                Name        = 'Maple release'
                Project     = $project
                Description = ''
                Archived    = $false
                Released    = $false
                StartDate   = [DateTime]::new(2027, 2, 3, 11, 0, 0)
                ReleaseDate = [DateTime]::new(2027, 3, 4, 17, 0, 0)
            }

            New-JiraVersion @parameters | Out-Null

            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                $payload = ConvertFrom-Json -InputObject $Body
                $payload.projectId -eq 481 -and $null -eq $payload.PSObject.Properties['project'] -and
                $payload.description -ceq '' -and $payload.archived -is [bool] -and -not $payload.archived -and
                $payload.released -is [bool] -and -not $payload.released -and
                $payload.startDate -ceq '2027-02-03' -and $payload.releaseDate -ceq '2027-03-04'
            }
        }

        It 'copies a piped version without sending its existing ID' {
            $version = [AtlassianPS.JiraPS.Version]@{
                Id          = 739
                Name        = 'Maple release'
                Project     = [long]481
                Description = 'Spring build'
                Archived    = $false
                Released    = $true
                StartDate   = [DateTime]::new(2027, 2, 3)
                ReleaseDate = [DateTime]::new(2027, 3, 4)
            }

            $result = $version | New-JiraVersion

            $result.Id | Should -Be 741
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                $payload = ConvertFrom-Json -InputObject $Body
                $null -eq $payload.PSObject.Properties['id'] -and
                $payload.projectId -eq 481 -and $payload.name -ceq 'Maple release' -and
                $payload.description -ceq 'Spring build' -and
                $payload.archived -is [bool] -and -not $payload.archived -and $true -eq $payload.released -and
                $payload.startDate -ceq '2027-02-03' -and $payload.releaseDate -ceq '2027-03-04'
            }
        }

        It 'does not post with WhatIf' {
            New-JiraVersion -Project 'MAPLE' -Name 'Maple release' -WhatIf
            Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
        }
    }
}

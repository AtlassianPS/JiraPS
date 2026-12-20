#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "Set-JiraIssueLabel" -Tag 'Unit' {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
            # $VerbosePreference = 'Continue'  # Uncomment for mock debugging

            #region Definitions
            $script:jiraServer = 'https://jira.example.com'
            #endregion Definitions

            #region Mocks
            Mock Get-JiraConfigServer -ModuleName JiraPS {
                Write-MockDebugInfo 'Get-JiraConfigServer'
                $jiraServer
            }

            Mock Get-JiraIssue -ModuleName JiraPS {
                Write-MockDebugInfo 'Get-JiraIssue' 'Key'
                $object = [AtlassianPS.JiraPS.Issue]@{
                    Id      = 123
                    Key     = $Key
                    RestURL = "$jiraServer/rest/api/2/issue/12345"
                }
                $object | Add-Member -NotePropertyName Labels -NotePropertyValue @('existingLabel1', 'existingLabel2') -Force
                return $object
            }

            Mock Resolve-JiraIssueObject -ModuleName JiraPS {
                Write-MockDebugInfo 'Resolve-JiraIssueObject' 'InputObject'
                Get-JiraIssue -Key $InputObject.Key
            }

            Mock Invoke-JiraMethod -ModuleName JiraPS -ParameterFilter { $Method -eq "Put" -and $Uri -like "$jiraServer/rest/api/*/issue/12345" } {
                Write-MockDebugInfo 'Invoke-JiraMethod' 'Method', 'Uri', 'Body'
            }

            Mock Invoke-JiraMethod -ModuleName JiraPS {
                Write-MockDebugInfo 'Invoke-JiraMethod' 'Method', 'Uri'
                throw "Unidentified call to Invoke-JiraMethod"
            }
            #endregion Mocks
        }

        Describe "Signature" {
            BeforeAll {
                $script:command = Get-Command -Name Set-JiraIssueLabel
            }

            Context "Parameter Types" {
                It "has a parameter '<parameter>' of type '<type>'" -TestCases @(
                    @{ parameter = 'Issue'; type = 'Issue' }
                    @{ parameter = 'Set'; type = 'String[]' }
                    @{ parameter = 'Add'; type = 'String[]' }
                    @{ parameter = 'Remove'; type = 'String[]' }
                    @{ parameter = 'Clear'; type = 'SwitchParameter' }
                    @{ parameter = 'Credential'; type = 'PSCredential' }
                ) {
                    param($parameter, $type)
                    $command | Should -HaveParameter $parameter
                    $command.Parameters[$parameter].ParameterType.Name | Should -Be $type
                }
            }

            Context "Mandatory Parameters" {}

            Context "Default Values" {}
        }

        Describe "Behavior" {
            It "Replaces all issue labels if the Set parameter is supplied" {
                { Set-JiraIssueLabel -Issue TEST-001 -Set 'testLabel1', 'testLabel2' } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Times 1 -ParameterFilter {
                    $Method -eq 'Put' -and
                    $URI -like '*/rest/api/2/issue/12345' -and
                    $Body -like '*update*labels*set*testLabel1*testLabel2*'
                }
            }

            It "Adds new labels if the Add parameter is supplied" {
                { Set-JiraIssueLabel -Issue TEST-001 -Add 'testLabel3' } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Times 1 -ParameterFilter {
                    $Method -eq 'Put' -and
                    $URI -like '*/rest/api/2/issue/12345' -and
                    $Body -like '*update*labels*set*testLabel3*'
                }
            }

            It "Removes labels if the Remove parameter is supplied" {
                { Set-JiraIssueLabel -Issue TEST-001 -Remove 'existingLabel1' } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Times 1 -ParameterFilter {
                    $Method -eq 'Put' -and
                    $URI -like '*/rest/api/2/issue/12345' -and
                    $Body -like '*update*labels*set*existingLabel2*'
                }
            }

            It "Clears all labels if the Clear parameter is supplied" {
                { Set-JiraIssueLabel -Issue TEST-001 -Clear } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Times 1 -ParameterFilter {
                    $Method -eq 'Put' -and
                    $URI -like '*/rest/api/2/issue/12345' -and
                    $Body -like '*update*labels*set*'
                }
            }

            It "Allows use of both Add and Remove parameters at the same time" {
                { Set-JiraIssueLabel -Issue TEST-001 -Add 'testLabel1' -Remove 'testLabel2' } | Should -Not -Throw
            }

            It "Does not emit pipeline output when -Add or -Remove are used without -PassThru" {
                # Regression guard: [List[T]].Remove() returns a bool, and an
                # un-discarded .ForEach({ ... }) collects those bools and bubbles
                # them into the cmdlet's output stream as $True / $False values.
                $output = Set-JiraIssueLabel -Issue TEST-001 -Add 'newLabel' -Remove 'existingLabel1'
                $output | Should -BeNullOrEmpty
            }
        }

        Describe "Input Validation" {
            Context "Positive cases" {
                It "Accepts an issue key for the -Issue parameter" {
                    { Set-JiraIssueLabel -Issue TEST-001 -Set 'testLabel1' } | Should -Not -Throw
                    Should -Invoke Get-JiraIssue -ModuleName JiraPS -Exactly -Times 1
                    Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
                }

                It "Accepts an issue object for the -Issue parameter" {
                    $issue = Get-JiraIssue -Key TEST-001
                    { Set-JiraIssueLabel -Issue $issue -Set 'testLabel1' } | Should -Not -Throw
                    Should -Invoke Get-JiraIssue -ModuleName JiraPS -Exactly -Times 2
                    Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
                }

                It "Accepts the output of Get-JiraIssue by pipeline for the -Issue parameter" {
                    # Not piped straight from the mock: see "Piping mocked output" in Tests/README.md.
                    $issue = Get-JiraIssue -Key TEST-001
                    { $issue | Set-JiraIssueLabel -Set 'testLabel1' } | Should -Not -Throw
                    Should -Invoke Get-JiraIssue -ModuleName JiraPS -Exactly -Times 2
                    Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
                }
            }

            Context "Negative cases" {
                It "Rejects -Clear:`$false before looking up or updating the issue" {
                    { Set-JiraIssueLabel -Issue TEST-001 -Clear:$false } |
                        Should -Throw -ErrorId 'ParameterArgumentValidationError,Set-JiraIssueLabel' -ExpectedMessage '*-Clear cannot be $false*'

                    Should -Invoke Resolve-JiraIssueObject -ModuleName JiraPS -Exactly -Times 0
                    Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 0
                }
            }
        }
    }
}

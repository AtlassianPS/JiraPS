#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.2.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "Set-JiraUser" -Tag 'Unit' {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
            # $VerbosePreference = 'Continue'  # Uncomment for mock debugging

            #region Definitions
            $script:jiraServer = 'http://jiraserver.example.com'
            $script:testUsername = 'powershell-test'
            $script:testDisplayName = 'PowerShell Test User'
            $script:testEmail = "$testUsername@example.com"
            $script:testDisplayNameChanged = "$testDisplayName Modified"
            $script:testEmailChanged = "$testUsername@example2.com"

            $script:restResultGet = @"
{
    "self": "$jiraServer/rest/api/2/user?username=$testUsername",
    "key": "$testUsername",
    "name": "$testUsername",
    "displayName": "$testDisplayName",
    "emailAddress": "$testEmail",
    "active": true
}
"@
            #endregion Definitions

            #region Mocks
            Mock Test-JiraCloudServer -ModuleName JiraPS { $false }

            Mock Get-JiraConfigServer -ModuleName JiraPS {
                Write-MockDebugInfo 'Get-JiraConfigServer'
                Write-Output $jiraServer
            }

            Mock Get-JiraUser -ModuleName JiraPS {
                Write-MockDebugInfo 'Get-JiraUser' 'UserName'
                $object = ConvertFrom-Json $restResultGet
                $object.PSObject.TypeNames.Insert(0, 'AtlassianPS.JiraPS.User')
                return $object
            }

            Mock Invoke-JiraMethod -ModuleName JiraPS -ParameterFilter { $Method -eq 'Put' -and $URI -eq "/rest/api/2/user?username=$testUsername" } {
                Write-MockDebugInfo 'Invoke-JiraMethod' 'Method', 'Uri'
                ConvertFrom-Json $restResultGet
            }

            Mock Invoke-JiraMethod -ModuleName JiraPS {
                Write-MockDebugInfo 'Invoke-JiraMethod' 'Method', 'Uri'
                throw "Unidentified call to Invoke-JiraMethod"
            }
            #endregion Mocks
        }

        Describe "Signature" {
            BeforeAll {
                $script:command = Get-Command -Name Set-JiraUser
            }

            Context "Parameter Types" {
                It "has a parameter '<parameter>' of type '<type>'" -TestCases @(
                    @{ parameter = 'User'; type = 'User' }
                    @{ parameter = 'DisplayName'; type = 'String' }
                    @{ parameter = 'EmailAddress'; type = 'String' }
                    @{ parameter = 'Active'; type = 'Boolean' }
                    @{ parameter = 'PassThru'; type = 'SwitchParameter' }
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
            It "Accepts a username as a String to the -User parameter" {
                { Set-JiraUser -User $testUsername -DisplayName $testDisplayNameChanged } | Should -Not -Throw
                Should -Invoke Get-JiraUser -ModuleName JiraPS -Exactly -Times 1
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
            }

            It "Accepts a AtlassianPS.JiraPS.User object to the -User parameter" {
                $user = Get-JiraUser -UserName $testUsername
                { Set-JiraUser -User $user -DisplayName $testDisplayNameChanged } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
            }

            It "Accepts pipeline input from Get-JiraUser" {
                # Not piped straight from the mock: see "Piping mocked output" in Tests/README.md.
                $user = Get-JiraUser -UserName $testUsername
                { $user | Set-JiraUser -DisplayName $testDisplayNameChanged } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
            }

            It "Modifies a user's DisplayName if the -DisplayName parameter is passed" {
                { Set-JiraUser -User $testUsername -DisplayName $testDisplayNameChanged } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
            }

            It "Modifies a user's EmailAddress if the -EmailAddress parameter is passed" {
                { Set-JiraUser -User $testUsername -EmailAddress $testEmailChanged } | Should -Not -Throw
                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1
            }

            It "Provides no output if the -PassThru parameter is not passed" {
                $output = Set-JiraUser -User $testUsername -DisplayName $testDisplayNameChanged
                $output | Should -BeNullOrEmpty
            }

            It "Outputs a AtlassianPS.JiraPS.User object if the -PassThru parameter is passed" {
                $output = Set-JiraUser -User $testUsername -DisplayName $testDisplayNameChanged -PassThru
                $output | Should -Not -BeNullOrEmpty
            }
        }

        Describe "Input Validation" {
            Context "Type Validation - Positive Cases" {}

            Context "Type Validation - Negative Cases" {}
        }

        Describe "Cloud Deployment" {
            BeforeAll {
                $script:testAccountId = '5b10a2844c20165700ede21a'

                Mock Test-JiraCloudServer -ModuleName JiraPS { $true }

                Mock Get-JiraUser -ModuleName JiraPS {
                    Write-MockDebugInfo 'Get-JiraUser' 'UserName'
                    $object = ConvertFrom-Json $restResultGet
                    $object | Add-Member -MemberType NoteProperty -Name 'AccountId' -Value $testAccountId
                    $object.PSObject.TypeNames.Insert(0, 'AtlassianPS.JiraPS.User')
                    return $object
                }

                Mock Invoke-JiraMethod -ModuleName JiraPS -ParameterFilter {
                    $Method -eq 'Put' -and
                    $URI -like "/rest/api/2/user?accountId=*"
                } {
                    Write-MockDebugInfo 'Invoke-JiraMethod' 'Method', 'Uri'
                    ConvertFrom-Json $restResultGet
                }
            }

            It "Uses accountId in the URI instead of username" {
                { Set-JiraUser -User $testUsername -DisplayName $testDisplayNameChanged } | Should -Not -Throw

                Should -Invoke Invoke-JiraMethod -ModuleName JiraPS -Exactly -Times 1 -ParameterFilter {
                    $Method -eq 'Put' -and
                    $URI -like "*accountId=$testAccountId*"
                }
            }
        }
    }
}

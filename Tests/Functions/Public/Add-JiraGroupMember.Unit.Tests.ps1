#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "Add-JiraGroupMember" -Tag 'Unit' {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            #region Definitions
            $script:jiraServer = 'http://jiraserver.example.com'

            # In most test cases, user 1 is a member of the group and user 2 is not
            $script:testGroupName = 'testGroup'
            $script:testUsername1 = 'testUsername1'
            $script:testUsername2 = 'testUsername2'
            #endregion Definitions

            #region Mocks
            Mock Test-JiraCloudServer -ModuleName JiraPS { $false }

            Mock Get-JiraGroup -ModuleName JiraPS {
                Write-MockDebugInfo 'Get-JiraGroup'
                $object = [PSCustomObject] @{
                    'Name' = $testGroupName
                    'Size' = 2
                }
                $object.PSObject.TypeNames.Insert(0, 'JiraPS.Group')
                return $object
            }

            Mock Resolve-JiraUser -ModuleName JiraPS {
                Write-MockDebugInfo 'Resolve-JiraUser' 'InputObject'
                foreach ($user in $InputObject) {
                    $object = [PSCustomObject] @{
                        'Name' = "$user"
                    }
                    $object.PSObject.TypeNames.Insert(0, 'AtlassianPS.JiraPS.User')
                    Write-Output $object
                }
            }

            Mock Get-JiraGroupMember -ModuleName JiraPS {
                Write-MockDebugInfo 'Get-JiraGroupMember'
                @(
                    [PSCustomObject] @{
                        'Name' = $testUsername1
                    }
                )
            }

            Mock ConvertTo-JiraGroup -ModuleName JiraPS {
                Write-MockDebugInfo 'ConvertTo-JiraGroup' 'InputObject'
                $InputObject
            }

            Mock Invoke-JiraRequest -ModuleName JiraPS {
                Write-MockDebugInfo 'Invoke-JiraRequest' 'Method', 'Uri', 'Body'
                return $true
            }
            #endregion Mocks
        }

        Describe "Signature" {

            It "Accepts a group name as a String to the -Group parameter" {
                { Add-JiraGroupMember -Group $testGroupName -User $testUsername2 } | Should -Not -Throw
                { Add-JiraGroupMember -Group $testGroupName -User $testUsername2 -PassThru } | Should -Not -Throw

                Should -Invoke -CommandName Get-JiraGroupMember -Exactly -Times 2
                Should -Invoke -CommandName Resolve-JiraUser -Exactly -Times 2
                Should -Invoke -CommandName Invoke-JiraRequest -ParameterFilter {
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupname'] -eq $testGroupName
                } -Exactly -Times 2
                Should -Invoke -CommandName ConvertTo-JiraGroup -Exactly -Times 1
            }

            It "Accepts a JiraPS.Group object to the -Group parameter" {
                $group = Get-JiraGroup -GroupName $testGroupName
                { Add-JiraGroupMember -Group $group -User $testUsername2 } | Should -Not -Throw

                Should -Invoke -CommandName Invoke-JiraRequest -ParameterFilter {
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupname'] -eq $testGroupName
                } -Exactly -Times 1
            }

            It "Accepts pipeline input from Get-JiraGroup" {
                { Get-JiraGroup -GroupName $testGroupName | Add-JiraGroupMember -User $testUsername2 } | Should -Not -Throw

                Should -Invoke -CommandName Invoke-JiraRequest -ParameterFilter {
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupname'] -eq $testGroupName
                } -Exactly -Times 1
            }
        }

        Describe "Behavior" {

            It "Tests to see if a provided user is currently a member of the provided JIRA group before attempting to add them" {
                { Add-JiraGroupMember -Group $testGroupName -User $testUsername1 -ErrorAction Stop } | Should -Throw -ExpectedMessage "*already a member*"

                Should -Invoke -CommandName Get-JiraGroupMember -Exactly -Times 1
            }

            It "Adds a user to a JIRA group if the user is not a member" {
                { Add-JiraGroupMember -Group $testGroupName -User $testUsername2 } | Should -Not -Throw

                Should -Invoke -CommandName Invoke-JiraRequest -ParameterFilter {
                    $Method -eq 'POST' -and
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupname'] -eq $testGroupName -and
                    $Body -match $testUsername2
                } -Exactly -Times 1
            }

            It "Adds multiple users to a JIRA group if they are passed to the -User parameter" {
                # Override our previous mock so we have no group members
                Mock Get-JiraGroupMember -ModuleName JiraPS { @() }

                # Should use the REST method twice, since at present, you can only add one group member per API call
                { Add-JiraGroupMember -Group $testGroupName -User $testUsername1, $testUsername2 } | Should -Not -Throw

                Should -Invoke -CommandName Invoke-JiraRequest -ParameterFilter {
                    $Method -eq 'Post' -and
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupname'] -eq $testGroupName
                } -Exactly -Times 2
            }

            It "adds every user to every group" {
                Mock Get-JiraGroupMember -ModuleName JiraPS { @() }

                Add-JiraGroupMember -Group 'groupA', 'groupB' -User $testUsername1, $testUsername2

                foreach ($groupName in 'groupA', 'groupB') {
                    foreach ($userName in $testUsername1, $testUsername2) {
                        Should -Invoke -CommandName Invoke-JiraRequest -ParameterFilter {
                            $GetParameter['groupname'] -eq $groupName -and
                            (ConvertFrom-Json $Body).name -eq $userName
                        } -Exactly -Times 1
                    }
                }
            }

            It "resolves the user once for all piped groups" {
                'groupA', 'groupB' | Add-JiraGroupMember -User $testUsername2

                Should -Invoke -CommandName Resolve-JiraUser -Exactly -Times 1
                Should -Invoke -CommandName Invoke-JiraRequest -Exactly -Times 2
            }

            It "rejects a group from another site before resolving users" {
                $group = [AtlassianPS.JiraPS.Group]@{
                    Name    = $testGroupName
                    RestUrl = 'https://other.example.com/rest/api/2/group?groupname=testGroup'
                }

                { Add-JiraGroupMember -Group $group -User $testUsername2 } | Should -Throw '*selected connection endpoint*'

                Should -Invoke -CommandName Resolve-JiraUser -Exactly -Times 0
                Should -Invoke -CommandName Invoke-JiraRequest -Exactly -Times 0
            }

            It "does not return the previous group when nothing was added to the next one" {
                Mock Get-JiraGroupMember -ModuleName JiraPS {
                    if ("$Group" -eq 'groupB') { [PSCustomObject]@{ Name = $testUsername2 } }
                }
                Mock Invoke-JiraRequest -ModuleName JiraPS { [PSCustomObject]@{ name = $GetParameter['groupname'] } }
                Mock ConvertTo-JiraGroup -ModuleName JiraPS { $InputObject | Where-Object { $_ } }

                $result = @(Add-JiraGroupMember -Group 'groupA', 'groupB' -User $testUsername2 -PassThru -ErrorAction SilentlyContinue)

                $result.name | Should -Be 'groupA'
            }
        }

        Describe "Error checking" {
            It "Gracefully handles cases where a provided user is already in the provided group" {
                { Add-JiraGroupMember -Group $testGroupName -User $testUsername1, $testUsername2 -ErrorAction SilentlyContinue } | Should -Not -Throw

                Should -Invoke -CommandName Invoke-JiraRequest -ParameterFilter {
                    $Method -eq 'Post' -and
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupname'] -eq $testGroupName
                } -Exactly -Times 1
            }
        }

        Describe "Cloud Deployment" {
            BeforeAll {
                Mock Test-JiraCloudServer -ModuleName JiraPS { $true }

                Mock Get-JiraGroupMember -ModuleName JiraPS {
                    Write-MockDebugInfo 'Get-JiraGroupMember'
                    @()
                }

                Mock Resolve-JiraUser -ModuleName JiraPS {
                    Write-MockDebugInfo 'Resolve-JiraUser' 'InputObject'
                    foreach ($user in $InputObject) {
                        $object = [PSCustomObject] @{
                            'Name'      = "$user"
                            'AccountId' = "abc123def456"
                        }
                        $object.PSObject.TypeNames.Insert(0, 'AtlassianPS.JiraPS.User')
                        Write-Output $object
                    }
                }
            }

            It "uses accountId in POST body when adding a user on Cloud" {
                { Add-JiraGroupMember -Group $testGroupName -User $testUsername2 } | Should -Not -Throw

                Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                    $Method -eq 'Post' -and
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupname'] -eq $testGroupName -and
                    $Body -match 'accountId'
                }
            }

            It "uses groupId when a Cloud group object provides one" {
                $group = [AtlassianPS.JiraPS.Group]@{
                    Id = 'cloud-group-id'
                }

                { Add-JiraGroupMember -Group $group -User $testUsername2 } | Should -Not -Throw

                Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter {
                    $Method -eq 'Post' -and
                    $URI -eq '/rest/api/2/group/user' -and
                    $GetParameter['groupId'] -eq 'cloud-group-id' -and
                    -not $GetParameter.ContainsKey('groupname') -and
                    $Body -match 'accountId'
                }
            }
        }
    }
}

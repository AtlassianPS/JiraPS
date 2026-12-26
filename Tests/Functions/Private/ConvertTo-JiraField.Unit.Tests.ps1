#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "ConvertTo-JiraField" -Tag 'Unit' {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            #region Definitions
            $script:sampleJson = '{"id":"issuetype","name":"Issue Type","custom":false,"orderable":true,"navigable":true,"searchable":true,"clauseNames":["issuetype","type"],"schema":{"type":"issuetype","system":"issuetype"}}'
            $script:sampleObject = ConvertFrom-Json -InputObject $sampleJson
            #endregion Definitions

            #region Mocks
            #endregion Mocks
        }

        Describe "Behavior" {
            Context "Object Conversion" {
                BeforeAll {
                    $script:result = ConvertTo-JiraField $sampleObject
                }

                It "creates PSObject from JSON input" {
                    $result | Should -Not -BeNullOrEmpty
                }

                It "returns AtlassianPS.JiraPS.Field" {
                    $result.PSObject.TypeNames[0] | Should -Be 'AtlassianPS.JiraPS.Field'
                    $result | Should -BeOfType [AtlassianPS.JiraPS.Field]
                }
            }

            Context "Property Mapping" {
                BeforeAll {
                    $script:result = ConvertTo-JiraField $sampleObject
                }

                It "defines 'Id' property with correct value" {
                    $result.Id | Should -Be 'issuetype'
                }

                It "defines 'Name' property with correct value" {
                    $result.Name | Should -Be 'Issue Type'
                }

                It "defines 'Custom' property with correct value" {
                    $result.Custom | Should -Be $false
                }

                It "records the site in 'SourceUri'" {
                    (ConvertTo-JiraField $sampleObject -SourceUri 'https://jira.example.com').SourceUri | Should -Be 'https://jira.example.com/'
                }
            }

            Context "Type Conversion" {
                BeforeAll {
                    $script:result = ConvertTo-JiraField $sampleObject
                }

                It "converts Custom to correct type" {
                    $result.Custom | Should -BeOfType [bool]
                }
            }

            Context "Pipeline Support" {
                It "accepts pipeline input" {
                    $result = $sampleObject | ConvertTo-JiraField
                    $result | Should -Not -BeNullOrEmpty
                }
            }
        }
    }
}

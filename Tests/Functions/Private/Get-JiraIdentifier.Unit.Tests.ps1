#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Get-JiraIdentifier' -Tag Unit {
        It 'returns <Expected> for <Case>' -ForEach @(
            @{ Case = 'an issue'; InputObject = [AtlassianPS.JiraPS.Issue]@{ Key = 'TEST-1'; Id = '10' }; Expected = 'TEST-1' }
            @{ Case = 'an issue without a key'; InputObject = [AtlassianPS.JiraPS.Issue]@{ Id = '10' }; Expected = '10' }
            @{ Case = 'a filter without a name'; InputObject = [AtlassianPS.JiraPS.Filter]@{ Id = '12345' }; Expected = '12345' }
            @{ Case = 'a field given by ID'; InputObject = [AtlassianPS.JiraPS.Field]'customfield_10'; Expected = 'customfield_10' }
            @{ Case = 'an issue type given by name'; InputObject = [AtlassianPS.JiraPS.IssueType]@{ Name = 'Bug' }; Expected = 'Bug' }
            @{ Case = 'a Cloud user'; InputObject = [AtlassianPS.JiraPS.User]@{ AccountId = 'account-1'; DisplayName = 'Same Name' }; Expected = 'account-1' }
            @{ Case = 'a Data Center user'; InputObject = [AtlassianPS.JiraPS.User]@{ Key = 'JIRAUSER10'; Name = 'user1'; DisplayName = 'Same Name' }; Expected = 'user1' }
            @{ Case = 'a group'; InputObject = [AtlassianPS.JiraPS.Group]@{ Name = 'admins'; Id = 'group-id' }; Expected = 'admins' }
            @{ Case = 'a group without a name'; InputObject = [AtlassianPS.JiraPS.Group]@{ Id = 'group-id' }; Expected = 'group-id' }
            @{ Case = 'text'; InputObject = 'some text'; Expected = 'some text' }
            @{ Case = 'the text of an object'; InputObject = "$([PSCustomObject]@{ Name = 'a'; ApiToken = 'sentinel' })"; Expected = '[REDACTED]' }
            @{ Case = 'a name that contains the text of an object'; InputObject = [AtlassianPS.JiraPS.User]@{ Name = 'a @{ApiToken=sentinel}' }; Expected = '[REDACTED]' }
            @{ Case = 'null'; InputObject = $null; Expected = '' }
        ) {
            Get-JiraIdentifier $InputObject | Should -BeExactly $Expected
        }
    }
}

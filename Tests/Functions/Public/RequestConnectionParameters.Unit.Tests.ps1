#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
    $script:requestCommands = @(
        'Add-JiraFilterPermission'
        'Add-JiraGroupMember'
        'Add-JiraIssueAttachment'
        'Add-JiraIssueComment'
        'Add-JiraIssueLink'
        'Add-JiraIssueWatcher'
        'Add-JiraIssueWorklog'
        'Find-JiraFilter'
        'Get-JiraComponent'
        'Get-JiraField'
        'Get-JiraFilter'
        'Get-JiraFilterPermission'
        'Get-JiraGroup'
        'Get-JiraGroupMember'
        'Get-JiraIssue'
        'Get-JiraIssueAttachment'
        'Save-JiraIssueAttachment'
        'Get-JiraIssueComment'
        'Get-JiraIssueCreateMetadata'
        'Get-JiraIssueEditMetadata'
        'Get-JiraIssueLink'
        'Get-JiraIssueLinkType'
        'Get-JiraIssueType'
        'Get-JiraIssueWatcher'
        'Get-JiraIssueWorklog'
        'Get-JiraPriority'
        'Get-JiraProject'
        'Get-JiraRemoteLink'
        'Get-JiraServerInformation'
        'Get-JiraStatus'
        'Get-JiraUser'
        'Get-JiraVersion'
        'Invoke-JiraIssueTransition'
        'Move-JiraVersion'
        'New-JiraFilter'
        'New-JiraGroup'
        'New-JiraIssue'
        'New-JiraUser'
        'New-JiraVersion'
        'Remove-JiraFilter'
        'Remove-JiraFilterPermission'
        'Remove-JiraGroup'
        'Remove-JiraGroupMember'
        'Remove-JiraIssue'
        'Remove-JiraIssueAttachment'
        'Remove-JiraIssueLink'
        'Remove-JiraIssueWatcher'
        'Remove-JiraRemoteLink'
        'Remove-JiraUser'
        'Remove-JiraVersion'
        'Set-JiraFilter'
        'Set-JiraIssue'
        'Set-JiraIssueLabel'
        'Set-JiraUser'
        'Set-JiraVersion'
    ) | ForEach-Object { @{ Name = $_ } }

    $script:connectionCommands = Get-Command -Module JiraPS |
        Where-Object { $_.Parameters.ContainsKey('Connection') } |
        ForEach-Object { @{ Name = $_.Name } }
}

Describe 'Jira request connection parameters' -Tag Unit {
    It 'uses connection selection as the sole authentication input on <Name>' -ForEach $requestCommands {
        $command = Get-Command -Name $Name -Module JiraPS

        $command.Parameters['Connection'].ParameterType | Should -Be ([Object])
        $command.Parameters['Connection'].Aliases | Should -Not -Contain 'Session'

        foreach ($parameter in @('Credential', 'ConnectionName', 'Uri', 'ApiToken', 'PersonalAccessToken', 'Anonymous', 'AuthenticationEmailAddress')) {
            $command.Parameters.ContainsKey($parameter) | Should -BeFalse -Because "$Name uses a connection created by Connect-Jira"
        }

        if ($Name -notin @('New-JiraUser', 'Set-JiraUser')) {
            $command.Parameters.ContainsKey('EmailAddress') | Should -BeFalse
        }
    }

    It 'offers connection name completion on <Name>' -ForEach $connectionCommands {
        $attributes = (Get-Command -Name $Name -Module JiraPS).Parameters['Connection'].Attributes

        @($attributes | Where-Object { $_ -is [ArgumentCompleter] -and $_.Type -eq [AtlassianPS.JiraPS.ConnectionNameCompleter] }) | Should -HaveCount 1
    }

    It 'keeps the email user field on New-JiraUser and Set-JiraUser' {
        foreach ($name in @('New-JiraUser', 'Set-JiraUser')) {
            (Get-Command -Name $name -Module JiraPS).Parameters['EmailAddress'].ParameterType | Should -Be ([String])
        }
    }
}

Describe 'Jira connection names' -Tag Unit {
    BeforeAll {
        . "$PSScriptRoot/../../Helpers/TestTools.ps1"
        $script:work = New-TestJiraConnection -Name name-work
        $script:spaced = New-TestJiraConnection -Name "name team's site" -BaseUri https://other.example.com
    }

    AfterAll {
        $work, $spaced | Disconnect-Jira
    }

    BeforeEach {
        Mock Invoke-JiraRequest -ModuleName JiraPS { }
    }

    It 'resolves <Value> to its connection' -ForEach @(
        @{ Value = 'name-work'; Expected = 'name-work' }
        @{ Value = 'NAME-WORK'; Expected = 'name-work' }
        @{ Value = "name team's site"; Expected = "name team's site" }
    ) {
        $expectedId = (Get-JiraConnection $Expected).InstanceId

        Invoke-JiraMethod '/rest/api/2/myself' -Connection $Value

        Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter { $RequestContext.InstanceId -eq $expectedId }
    }

    It 'still accepts a connection object' {
        Invoke-JiraMethod '/rest/api/2/myself' -Connection $spaced

        Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 1 -ParameterFilter { $RequestContext.InstanceId -eq $spaced.InstanceId }
    }

    It 'rejects <Case> before any request' -ForEach @(
        @{ Case = 'an unknown name'; Value = 'name-missing'; Message = "*No Jira connection is named 'name-missing'.*" }
        @{ Case = 'a blank name'; Value = ' '; Message = '*Name cannot be empty.*' }
        @{ Case = 'a numeric value'; Value = 123; Message = '*Pass a Jira connection or its name*' }
    ) {
        { Invoke-JiraMethod '/rest/api/2/myself' -Connection $Value } | Should -Throw -ExpectedMessage $Message

        Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
    }

    It 'stops before a mutation when a default parameter names a closed connection' {
        $PSDefaultParameterValues = @{ 'Remove-JiraIssue:Connection' = 'name-closed' }

        { Remove-JiraIssue PROJ-1 -Confirm:$false } | Should -Throw "*No Jira connection is named 'name-closed'.*"

        Should -Invoke Invoke-JiraRequest -ModuleName JiraPS -Exactly 0
    }

    It 'completes connection names matching the prefix' {
        $line = 'Get-JiraIssue -Key PROJ-1 -Connection name-'
        $completions = (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches.CompletionText

        $completions | Should -Contain "'name-work'"
        $completions | Should -Not -Contain "'name team''s site'"

        $line = "Get-JiraIssue -Key PROJ-1 -Connection 'name t"
        (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches.CompletionText | Should -Be "'name team''s site'"
    }

    It 'completes connection names while JiraPS 2 is loaded too' {
        $old = New-Module -Name JiraPS -ScriptBlock { function Get-JiraSession { } } | Import-Module -PassThru
        try {
            $line = "Get-JiraIssue -Connection 'name t"
            (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches.CompletionText | Should -Be "'name team''s site'"
        }
        finally { Remove-Module -ModuleInfo $old }
    }

    It 'completes <Value> as one literal connection name' -ForEach @(
        @{ Value = '-All' }
        @{ Value = '01' }
        @{ Value = '12.30' }
        @{ Value = "team’s site" }
    ) {
        $target = New-TestJiraConnection -Name $Value
        try {
            $line = 'Disconnect-Jira '
            $match = (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches |
                Where-Object ListItemText -EQ $Value
            $command = [ScriptBlock]::Create($line + $match.CompletionText)
            $argument = $command.Ast.EndBlock.Statements[0].PipelineElements[0].CommandElements[1]
            $argument | Should -BeOfType ([Management.Automation.Language.StringConstantExpressionAst])
            $argument.Value | Should -BeExactly $Value
        }
        finally {
            $target | Disconnect-Jira
        }
    }
}

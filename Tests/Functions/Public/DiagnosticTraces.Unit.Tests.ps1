#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment

    # JiraPS calls ConvertFrom-AtlassianDocumentFormat for each returned text, so it stays silent.
    $script:publicCommands = Get-Command -Module JiraPS -CommandType Function |
        Where-Object Name -NE 'ConvertFrom-AtlassianDocumentFormat'
    # The other converters receive any number of objects to convert, so they do not write a message for each one.
    $script:pipelineCommands = $script:publicCommands | Where-Object {
        $_.Name -notlike 'Convert*' -and
        ($_.Parameters.Values.Attributes | Where-Object { $_.ValueFromPipeline -or $_.ValueFromPipelineByPropertyName })
    }
}

Describe "Messages of all functions" -Tag Unit {
    BeforeAll {
        $module = Get-Module JiraPS
        # The syntax tree has no comments, so a message that is commented out does not count.
        $script:messages = foreach ($function in & $module { Get-Command -Module JiraPS -CommandType Function }) {
            $body = $function.ScriptBlock.Ast.Body
            $commands = $body.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)
            foreach ($command in $commands) {
                $writer = "$($command.GetCommandName())" -replace '^.*\\'
                if ($writer -notmatch '^Write-(Atlassian)?(Verbose|Debug|Warning)(Message)?$') { continue }

                $quotedText = $command.Find({ $args[0].StringConstantType -like '*Quoted*' }, $true)
                [PSCustomObject]@{
                    Function = $function.Name
                    IsPublic = $module.ExportedFunctions.ContainsKey($function.Name)
                    Block    = 'Begin', 'Process', 'End' | Where-Object {
                        $extent = $body."${_}Block".Extent
                        $extent -and $command.Extent.StartOffset -ge $extent.StartOffset -and $command.Extent.EndOffset -le $extent.EndOffset
                    }
                    Writer   = $writer
                    Text     = $quotedText.Value
                    Command  = "$command"
                }
            }
        }
    }

    It "<_.Name> writes its start, parameters and end once, in the matching blocks" -ForEach $publicCommands {
        $name = $_.Name
        $own = $messages | Where-Object Function -EQ $name
        $verbose = $own | Where-Object Writer -EQ 'Write-AtlassianVerboseMessage'
        $parameters = $own | Where-Object Command -Like '*-BoundParameters*'
        # A process block does not run for an empty pipeline, so commands without pipeline input work in the end block.
        $workBlock = if ($_.ScriptBlock.Ast.Body.ProcessBlock) { 'Process' } else { 'End' }

        ($verbose | Where-Object Text -CEQ 'Function started').Block | Should -Be 'Begin'
        $parameters.Writer | Should -Be 'Write-AtlassianDebugMessage'
        $parameters.Block | Should -Be $workBlock
        $parameters.Command | Should -Match '-BoundParameters\s+(\(Protect-JiraUserContent\s+-BoundParameters\s+)?\$PSBoundParameters\b'
        ($verbose | Where-Object Text -CEQ 'Complete').Block | Should -Be 'End'
    }

    It "<_.Name> names each piped input" -ForEach $pipelineCommands {
        $name = $_.Name
        $processing = $messages | Where-Object { $_.Function -eq $name -and $_.Text -clike 'Processing*' }

        $processing | Should -Not -BeNullOrEmpty
        $processing | Where-Object {
            $_.Writer -ne 'Write-AtlassianVerboseMessage' -or $_.Block -ne 'Process' -or $_.Command -notmatch '"Processing[^\[]*\[\$'
        } | ForEach-Object Command | Should -BeNullOrEmpty
    }

    It "writes no start or end message in private functions" {
        $messages | Where-Object { -not $_.IsPublic -and $_.Text -match '^(Function (started|ended)|Complete)\W*$' } |
            ForEach-Object { "$($_.Function): $($_.Command)" } | Should -BeNullOrEmpty
    }

    It "starts no warning with the function name" {
        $messages | Where-Object { $_.Writer -eq 'Write-Warning' -and $_.Text -match "^\W*((PSCmdlet\.)?MyInvocation|$($_.Function))\b" } |
            ForEach-Object { "$($_.Function): $($_.Command)" } | Should -BeNullOrEmpty
    }

    It "uses the message functions of AtlassianPS.Configuration" {
        $messages | Where-Object Writer -In 'Write-Verbose', 'Write-Debug' |
            ForEach-Object { "$($_.Function): $($_.Command)" } | Should -BeNullOrEmpty
    }
}

InModuleScope JiraPS {
    Describe "Diagnostic traces" -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:originalStyle = & (Get-Module AtlassianPS.Configuration) { $script:Configuration['Message'] }
            & (Get-Module AtlassianPS.Configuration) { $script:Configuration['Message'] = [AtlassianPS.MessageStyle]::new(0, $false, $false, $true) }
        }

        AfterAll {
            & (Get-Module AtlassianPS.Configuration) { param($Style) $script:Configuration['Message'] = $Style } $script:originalStyle
        }

        It "redacts comments, descriptions and rich text on <Deployment>" -ForEach @(
            @{ Deployment = 'Cloud' }
            @{ Deployment = 'Server' }
        ) {
            $connection = New-TestJiraConnection -Name "diagnostic-$Deployment" -DeploymentType $Deployment
            $issue = [AtlassianPS.JiraPS.Issue]@{ Key = 'TEST-1'; RestUrl = 'https://jira.example.com/rest/api/2/issue/1' }
            try {
                $output = & {
                    Add-JiraIssueComment -Issue $issue -Comment 'sentinel-comment' -Connection $connection -WhatIf -Debug
                    Add-JiraIssueWorklog -Issue $issue -Comment 'sentinel-comment' -TimeSpent 1:00 -DateStarted (Get-Date) -Connection $connection -WhatIf -Debug
                    Set-JiraIssue -Issue $issue -AddComment 'sentinel-comment' -Description 'sentinel-description' -Connection $connection -WhatIf -Debug
                    $null = ConvertTo-AtlassianDocumentFormat -Markdown 'sentinel-markdown' -Debug
                } 5>&1 | Out-String
            }
            finally { $connection.Dispose() }

            $output | Should -Match '\[Add-JiraIssueComment\] PSBoundParameters:'
            $output | Should -Match '\[Add-JiraIssueWorklog\] PSBoundParameters:'
            $output | Should -Match '\[Set-JiraIssue\] PSBoundParameters:'
            $output | Should -Match '\[ConvertTo-AtlassianDocumentFormat\] PSBoundParameters:'
            $output | Should -Match 'REDACTED'
            $output | Should -Not -Match 'sentinel-(comment|description|markdown)'
        }

        It "names the Jira command instead of the shared writer" {
            $output = & {
                ConvertTo-AtlassianDocumentFormat -Markdown 'text' -Debug
                Clear-JiraCache -Verbose
            } *>&1 | Out-String

            $output | Should -Match '\[ConvertTo-AtlassianDocumentFormat\] Parsing'
            $output | Should -Match '\[Clear-JiraCache\] '
            $output | Should -Not -Match 'Write-DebugMessage|Write-VerboseMessage'
        }

        It "shows that a command was called when the pipeline is empty" {
            $output = @() | Get-JiraIssue -Verbose 4>&1

            $output.Message | Should -Be @('[Get-JiraIssue] Function started', '[Get-JiraIssue] Complete')
        }

        It "runs commands without pipeline input when the pipeline is empty" {
            $connection = New-TestJiraConnection -Name 'diagnostic-empty' -DeploymentType Server
            $originalConfiguration = Get-JiraResponseHeaderLogConfiguration
            try {
                (@() | Get-JiraConnection).Name | Should -Contain 'diagnostic-empty'

                Set-JiraResponseHeaderLogConfiguration -Include 'X-Test'
                (@() | Get-JiraResponseHeaderLogConfiguration).Include | Should -Be 'X-Test'

                $output = @() | Set-JiraResponseHeaderLogConfiguration -Disable -Verbose 4>&1
                $output[-1].Message | Should -Be '[Set-JiraResponseHeaderLogConfiguration] Complete'
                Get-JiraResponseHeaderLogConfiguration | Should -BeNullOrEmpty
            }
            finally {
                $script:JiraResponseHeaderLogConfiguration = $originalConfiguration
                $connection.Dispose()
            }
        }

        It "names an issue that has only an ID and a URL" {
            $connection = New-TestJiraConnection -Name 'diagnostic-id' -DeploymentType Server
            $issue = [AtlassianPS.JiraPS.Issue]@{ Id = '10'; RestUrl = 'https://jira.example.com/rest/api/2/issue/10' }
            try { $output = $issue | Remove-JiraIssue -Connection $connection -WhatIf -Verbose 4>&1 }
            finally { $connection.Dispose() }

            $output.Message | Should -Contain '[Remove-JiraIssue] Processing [10]'
        }

        It "<_> names the piped issue and the watcher" -ForEach 'Add-JiraIssueWatcher', 'Remove-JiraIssueWatcher' {
            $connection = New-TestJiraConnection -Name 'diagnostic-watcher' -DeploymentType Cloud
            $issue = [AtlassianPS.JiraPS.Issue]@{ Key = 'TEST-1'; RestUrl = 'https://jira.example.com/rest/api/2/issue/10' }
            $user = [AtlassianPS.JiraPS.User]@{ AccountId = 'account-1'; RestUrl = 'https://jira.example.com/rest/api/2/user?accountId=account-1' }
            try { $output = $issue | & $_ -Watcher $user -Connection $connection -WhatIf -Verbose 4>&1 }
            finally { $connection.Dispose() }

            $output.Message | Should -Contain "[$_] Processing [TEST-1]"
            $output.Message | Should -Contain "[$_] Processing [account-1]"
        }

        It "names the date of each piped worklog" {
            $connection = New-TestJiraConnection -Name 'diagnostic-worklog' -DeploymentType Server
            $issue = [AtlassianPS.JiraPS.Issue]@{ Key = 'TEST-1'; RestUrl = 'https://jira.example.com/rest/api/2/issue/10' }
            try {
                $output = [DateTime]'2018-01-01', [DateTime]'2018-01-02' |
                    Add-JiraIssueWorklog -Issue $issue -Comment 'comment' -TimeSpent 1:00 -Connection $connection -WhatIf -Verbose 4>&1
            }
            finally { $connection.Dispose() }

            $output.Message | Should -Contain '[Add-JiraIssueWorklog] Processing [TEST-1] with time spent [01:00:00], started [2018-01-01T00:00:00]'
            $output.Message | Should -Contain '[Add-JiraIssueWorklog] Processing [TEST-1] with time spent [01:00:00], started [2018-01-02T00:00:00]'
        }

        It "does not show the properties of an object piped to Find-JiraFilter" {
            $connection = New-TestJiraConnection -Name 'diagnostic-object' -DeploymentType Cloud
            Mock Invoke-WebRequest -ModuleName JiraPS {
                $json = '{"startAt":0,"maxResults":50,"total":0,"isLast":true,"values":[]}'
                [PSCustomObject]@{
                    StatusCode       = 200
                    Headers          = @{}
                    Content          = $json
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($json))
                }
            }
            try {
                $output = & {
                    $first = [PSCustomObject]@{ AccountId = 'account-1'; ApiToken = 'sentinel-token' }
                    $second = [PSCustomObject]@{ AccountId = 'account-2'; 'API Token' = 'sentinel-token' }
                    $first, $second | Find-JiraFilter -Connection $connection -Debug -Verbose
                    , @($first, $second) | Find-JiraFilter -Connection $connection -Debug -Verbose
                    'My name' | Find-JiraFilter -Connection $connection -Debug -Verbose
                } 4>&1 5>&1
            }
            finally { $connection.Dispose() }

            Should -Invoke Invoke-WebRequest -ModuleName JiraPS -Times 5 -Exactly
            $output.Message | Should -Contain '[Find-JiraFilter] Processing [[REDACTED]]'
            $output.Message | Should -Contain '[Find-JiraFilter] Processing [My name]'
            $output.Message -join "`n" | Should -Not -Match 'sentinel'
        }

        It "writes the same number of messages for one issue as for many" {
            $connection = New-TestJiraConnection -Name 'diagnostic-count' -DeploymentType Server
            Mock Invoke-WebRequest -ModuleName JiraPS {
                $issues = foreach ($number in 1..$script:issueCount) {
                    @{
                        id     = "$number"
                        key    = "TEST-$number"
                        self   = "https://jira.example.com/rest/api/2/issue/$number"
                        fields = @{
                            summary     = 'summary'
                            description = 'description'
                            status      = @{ id = '1'; name = 'Open' }
                            assignee    = @{ name = 'user'; displayName = 'User' }
                        }
                    }
                }
                $json = ConvertTo-Json -InputObject @{ startAt = 0; maxResults = 25; total = $script:issueCount; issues = @($issues) } -Depth 5
                [PSCustomObject]@{
                    StatusCode       = 200
                    Headers          = @{}
                    Content          = $json
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($json))
                }
            }
            try {
                $counts = foreach ($count in 1, 10) {
                    $script:issueCount = $count
                    $output = Get-JiraIssue -Query 'project = TEST' -Connection $connection -Debug -Verbose 4>&1 5>&1
                    @($output | Where-Object { $_ -is [AtlassianPS.JiraPS.Issue] }).Count | Should -Be $count
                    @($output | Where-Object { $_ -is [System.Management.Automation.InformationalRecord] }).Count
                }
            }
            finally { $connection.Dispose() }

            $counts[0] | Should -BeGreaterThan 0
            $counts[1] | Should -Be $counts[0]
        }

        It "traces each piped value in the process block" {
            $connection = New-TestJiraConnection -Name 'diagnostic-pipeline' -DeploymentType Cloud
            Mock Invoke-JiraRequest -ModuleName JiraPS {}
            $owners = @(
                [PSCustomObject]@{ AccountId = 'first-account' }
                [PSCustomObject]@{ AccountId = 'second-account' }
            )
            try {
                $output = & { $owners | Find-JiraFilter -Connection $connection -Debug } 5>&1 | Out-String
            }
            finally { $connection.Dispose() }

            $output | Should -Match 'AccountId: first-account'
            $output | Should -Match 'AccountId: second-account'
        }

        It "emits no debug records when debugging is disabled" {
            $output = ConvertTo-AtlassianDocumentFormat -Markdown 'text' -Debug:$false 5>&1

            $output | Where-Object { $_ -is [System.Management.Automation.DebugRecord] } | Should -BeNullOrEmpty
        }

        It "traces parameters before connection resolution fails" {
            Mock Confirm-JiraCandidate { throw 'expected-diagnostic-failure' }
            $script:diagnosticError = $null
            $output = & {
                try { Connect-Jira -Name diagnostic -Uri https://example.com -EmailAddress user@example.com -ApiToken sentinel-token -Debug }
                catch { $script:diagnosticError = $_ }
            } 5>&1 | Out-String

            $output | Should -Match '\[Connect-Jira\] PSBoundParameters:'
            $output | Should -Match 'diagnostic'
            $output | Should -Not -Match 'sentinel-token'
            $script:diagnosticError.Exception.Message | Should -Be 'expected-diagnostic-failure'
        }
    }
}

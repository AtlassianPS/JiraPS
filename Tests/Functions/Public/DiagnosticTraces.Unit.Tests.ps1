#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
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

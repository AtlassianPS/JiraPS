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
                    $null = ConvertFrom-AtlassianDocumentFormat -InputObject 'sentinel-text' -Debug
                } 5>&1 | Out-String
            }
            finally { $connection.Dispose() }

            $output | Should -Match '\[Add-JiraIssueComment\] PSBoundParameters:'
            $output | Should -Match '\[Add-JiraIssueWorklog\] PSBoundParameters:'
            $output | Should -Match '\[Set-JiraIssue\] PSBoundParameters:'
            $output | Should -Match '\[ConvertTo-AtlassianDocumentFormat\] PSBoundParameters:'
            $output | Should -Match '\[ConvertFrom-AtlassianDocumentFormat\] PSBoundParameters:'
            $output | Should -Match 'REDACTED'
            $output | Should -Not -Match 'sentinel-(comment|description|markdown|text)'
        }

        It "names the Jira command instead of the shared writer" {
            $output = ConvertTo-AtlassianDocumentFormat -Markdown 'text' -Debug -Verbose *>&1 | Out-String

            $output | Should -Match '\[ConvertTo-AtlassianDocumentFormat\] Function started'
            $output | Should -Match '\[ConvertTo-AtlassianDocumentFormat\] Parsing'
            $output | Should -Not -Match 'Write-DebugMessage|Write-VerboseMessage'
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

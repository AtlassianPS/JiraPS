#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

Describe 'ShouldProcess targets' -Tag Unit {
    BeforeAll {
        . "$PSScriptRoot/../../Helpers/TestTools.ps1"

        $script:work = New-TestJiraConnection -Name target-work

        # WhatIf messages go straight to the host, so only a transcript captures them.
        function Get-WhatIfText {
            param([ScriptBlock]$Command)

            $path = Join-Path $TestDrive "$([Guid]::NewGuid()).txt"
            $null = Start-Transcript -Path $path
            try { $null = & $Command }
            finally { $null = Stop-Transcript }
            Get-Content -Path $path -Raw
        }
    }

    AfterAll {
        $work | Disconnect-Jira
    }

    BeforeEach {
        Mock Invoke-JiraRequest -ModuleName JiraPS { throw 'WhatIf must not send a request.' }
    }

    It 'shows the current version name when Set-JiraVersion does not rename it' {
        Mock Get-JiraVersion -ModuleName JiraPS {
            [AtlassianPS.JiraPS.Version]@{ Id = '10001'; Name = '1.0'; RestUrl = 'https://jira.example.com/rest/api/2/version/10001' }
        }

        $text = Get-WhatIfText { Set-JiraVersion -Version 10001 -Description 'Updated' -Connection $work -WhatIf }

        $text | Should -BeLike "*`"1.0 on connection 'target-work'`"*"
    }

    It 'shows the name of a version created from an object' {
        $version = [AtlassianPS.JiraPS.Version]@{ Name = '2.0'; Project = 10000 }

        $text = Get-WhatIfText { New-JiraVersion -InputObject $version -Connection $work -WhatIf }

        $text | Should -BeLike "*`"2.0 on connection 'target-work'`"*"
    }

    It 'shows each group created by New-JiraGroup separately' {
        $text = Get-WhatIfText { New-JiraGroup -GroupName 'first', 'second' -Connection $work -WhatIf }

        $text | Should -BeLike "*`"first on connection 'target-work'`"*"
        $text | Should -BeLike "*`"second on connection 'target-work'`"*"
    }

    It 'shows the resolved issue key when removing the attachments of an issue' {
        Mock Resolve-JiraIssueObject -ModuleName JiraPS {
            [AtlassianPS.JiraPS.Issue]@{ Id = '10100'; Key = 'TEST-1'; RestUrl = 'https://jira.example.com/rest/api/2/issue/10100' }
        }
        Mock Get-JiraIssueAttachment -ModuleName JiraPS { [AtlassianPS.JiraPS.Attachment]@{ Id = '123'; FileName = 'report.txt' } }

        $text = Get-WhatIfText { Remove-JiraIssueAttachment -Issue '10100' -Connection $work -WhatIf }

        $text | Should -BeLike "*`"TEST-1 on connection 'target-work'`"*"
    }

    It 'shows the username next to the display name when removing a user' {
        $user = [AtlassianPS.JiraPS.User]@{ Name = 'jdoe'; DisplayName = 'Jane Doe'; RestUrl = 'https://jira.example.com/rest/api/2/user?username=jdoe' }

        $text = Get-WhatIfText { Remove-JiraUser -User $user -Connection $work -WhatIf }

        $text | Should -BeLike "*`"Jane Doe (jdoe) on connection 'target-work'`"*"
    }

    It 'shows the attachment, connection and destination when saving an attachment' {
        $attachment = [AtlassianPS.JiraPS.Attachment]@{ Id = '123'; FileName = 'report.txt'; Content = 'https://jira.example.com/secure/attachment/123/report.txt' }
        $destination = Join-Path $TestDrive 'chosen-name.txt'

        $text = Get-WhatIfText { Save-JiraIssueAttachment -Attachment $attachment -Path $destination -Connection $work -WhatIf }

        $text.Contains("`"report.txt on connection 'target-work' -> $destination`"") | Should -BeTrue
    }

    It 'keeps the resolved path of Invoke-JiraMethod' {
        $text = Get-WhatIfText { Invoke-JiraMethod '/rest/api/2/group' -Method Post -Connection $work -WhatIf }

        $text | Should -BeLike "*`"https://jira.example.com/rest/api/2/group on connection 'target-work'`"*"
    }
}

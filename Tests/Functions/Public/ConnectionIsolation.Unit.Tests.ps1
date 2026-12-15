#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

BeforeAll {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Connection request isolation' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
        }

        BeforeEach {
            $script:previousDefault = Get-JiraConnection -Default
            $script:requests = [Collections.Generic.List[Object]]::new()
            $script:first = New-TestJiraConnection -Name isolation-first -PersonalAccessToken first-secret -Username validated-user
            $script:second = New-TestJiraConnection -Name isolation-second -PersonalAccessToken second-secret -Username validated-user
            Mock Invoke-WebRequest {
                $script:requests.Add([PSCustomObject]@{
                        Uri           = $Uri
                        Session       = $WebSession
                        Authorization = $Headers.Authorization
                    })
                $content = '{"name":"result"}'
                [PSCustomObject]@{
                    StatusCode       = 200
                    Content          = $content
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($content))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                }
            }
        }

        AfterEach {
            foreach ($connection in @($first, $second)) {
                if ($connection.State -eq 'Active') { $connection | Disconnect-Jira }
            }
            if ($previousDefault -and $previousDefault.State -eq 'Active') { $null = $previousDefault | Select-JiraConnection }
        }

        It 'uses the selected identity and cookies while rejecting authentication overrides' {
            $null = $first | Select-JiraConnection
            $cookie = [Net.Cookie]::new('session', 'original-cookie', '/', 'jira.example.com')
            $first.GetWebSession().Cookies.Add($cookie)
            { Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first -PersonalAccessToken override-secret } | Should -Throw
            $requests.Count | Should -Be 0
            $null = Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first

            $requests[0].Authorization | Should -Be 'Bearer first-secret'
            $requests[0].Session.Cookies.Count | Should -Be 1
            [Object]::ReferenceEquals($requests[0].Session, $first.GetWebSession()) | Should -BeTrue
            $first.GetWebSession().Cookies.Count | Should -Be 1
            $first.GetAuthorizationHeader() | Should -Be 'Bearer first-secret'
            (Get-JiraConnection -Default).InstanceId | Should -Be $first.InstanceId
            $null = Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $second

            $requests[1].Authorization | Should -Be 'Bearer second-secret'
        }

        It 'rejects legacy credentials on an ordinary Jira command before transport' {
            $null = $first | Select-JiraConnection
            $cookie = [Net.Cookie]::new('session', 'original-cookie', '/', 'jira.example.com')
            $first.GetWebSession().Cookies.Add($cookie)
            $password = [Security.SecureString]::new()
            foreach ($character in 'override-secret'.ToCharArray()) {
                $password.AppendChar($character)
            }
            $credential = [PSCredential]::new('override-user', $password)

            try {
                { Get-JiraField -Refresh -Connection $first -Credential $credential } | Should -Throw -ErrorId 'NamedParameterNotFound,*'
                $requests.Count | Should -Be 0
                $first.GetWebSession().Cookies.Count | Should -Be 1
                $first.GetAuthorizationHeader() | Should -Be 'Bearer first-secret'
                (Get-JiraConnection -Default).InstanceId | Should -Be $first.InstanceId
            }
            finally { $password.Dispose() }
        }

        It 'retains the resolved context through retry after another connection becomes default' {
            $null = $first | Select-JiraConnection
            $script:attempt = 0
            Mock Test-ServerResponse {
                $script:attempt++
                if ($script:attempt -eq 1) {
                    $null = $second | Select-JiraConnection
                    return $true
                }
                $false
            }
            $result = Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first

            $result.name | Should -Be 'result'
            $requests.Count | Should -Be 2
            foreach ($request in $requests) { $request.Authorization | Should -Be 'Bearer first-secret' }
            [Object]::ReferenceEquals($requests[0].Session, $requests[1].Session) | Should -BeTrue
            (Get-JiraConnection -Default).InstanceId | Should -Be $second.InstanceId
            $first.GetAuthorizationHeader() | Should -Be 'Bearer first-secret'
        }

        It 'uses the explicit connection for a filter lookup and every search page' {
            $null = $second | Select-JiraConnection
            Mock Invoke-WebRequest {
                $script:requests.Add([PSCustomObject]@{
                        Uri           = $Uri
                        Session       = $WebSession
                        Authorization = $Headers.Authorization
                    })
                if ($Uri.AbsolutePath -eq '/rest/api/2/filter/12844') {
                    $payload = @{
                        id        = 12844
                        searchUrl = 'https://jira.example.com/rest/api/2/search?jql=project%3DTEST'
                    }
                }
                else {
                    $page = if ("$Uri" -match 'startAt=1') { 1 } else { 0 }
                    $payload = @{
                        startAt    = $page
                        maxResults = 1
                        total      = 2
                        issues     = @(@{ id = $page + 1; key = "TEST-$($page + 1)"; fields = @{ summary = "Issue $page" } })
                    }
                }
                $content = $payload | ConvertTo-Json -Depth 5
                [PSCustomObject]@{
                    StatusCode       = 200
                    Content          = $content
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($content))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                }
            }
            $result = @(Get-JiraIssue -Filter 12844 -PageSize 1 -Connection $first)

            $result.Key | Should -Be @('TEST-1', 'TEST-2')
            $requests.Count | Should -Be 3
            $requests[0].Uri.AbsolutePath | Should -Be '/rest/api/2/filter/12844'
            $requests[1].Uri.AbsolutePath | Should -Be '/rest/api/2/search'
            $requests[2].Uri.Query | Should -Match 'startAt=1'
            foreach ($request in $requests) { $request.Authorization | Should -Be 'Bearer first-secret' }
            foreach ($request in $requests) { [Object]::ReferenceEquals($request.Session, $first.GetWebSession()) | Should -BeTrue }
            (Get-JiraConnection -Default).InstanceId | Should -Be $second.InstanceId
        }

        It 'rejects caller authentication headers before network access' {
            { Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first -Headers @{ Authorization = 'Bearer wrong' } } | Should -Throw
            { Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first -Headers @{ Cookie = 'wrong' } } | Should -Throw
            $requests.Count | Should -Be 0
        }

        It 'caches and refreshes <CommandName> <Lookup> independently per connection' -ForEach @(
            @{ CommandName = 'Get-JiraField'; Lookup = 'catalogue'; Selector = @{} }
            @{ CommandName = 'Get-JiraIssueType'; Lookup = 'catalogue'; Selector = @{} }
            @{ CommandName = 'Get-JiraIssueLinkType'; Lookup = 'catalogue'; Selector = @{} }
            @{ CommandName = 'Get-JiraIssueLinkType'; Lookup = 'ID'; Selector = @{ LinkType = 1 } }
            @{ CommandName = 'Get-JiraStatus'; Lookup = 'catalogue'; Selector = @{} }
            @{ CommandName = 'Get-JiraStatus'; Lookup = 'ID'; Selector = @{ Status = 1 } }
            @{ CommandName = 'Get-JiraStatus'; Lookup = 'name'; Selector = @{ Status = 'Open' } }
            @{ CommandName = 'Get-JiraPriority'; Lookup = 'catalogue'; Selector = @{} }
            @{ CommandName = 'Get-JiraPriority'; Lookup = 'ID'; Selector = @{ Id = 1 } }
        ) {
            $script:JiraCache = @{}
            $script:catalogueName = 'original'
            Mock Invoke-WebRequest {
                $script:requests.Add($Uri)
                $record = @{ id = '1'; name = $script:catalogueName; inward = 'is blocked by'; outward = 'blocks' }
                $payload = if ($Uri.AbsolutePath -eq '/rest/api/2/issueLinkType') { @{ issueLinkTypes = @($record) } }
                elseif ($Uri.AbsolutePath -match '/(field|issuetype|status|priority)$') { , @($record) }
                else { $record }
                $content = ConvertTo-Json -InputObject $payload -Depth 5
                [PSCustomObject]@{
                    StatusCode       = 200
                    Content          = $content
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($content))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                }
            }

            (& $CommandName @Selector -Connection $first).Name | Should -Be 'original'
            $script:catalogueName = 'fresh'
            (& $CommandName @Selector -Connection $first).Name | Should -Be 'original'
            $requests.Count | Should -Be 1

            (& $CommandName @Selector -Connection $second).Name | Should -Be 'fresh'
            (& $CommandName @Selector -Connection $first).Name | Should -Be 'original'
            $requests.Count | Should -Be 2

            (& $CommandName @Selector -Refresh -Connection $first).Name | Should -Be 'fresh'
            (& $CommandName @Selector -Connection $first).Name | Should -Be 'fresh'
            $requests.Count | Should -Be 3

            foreach ($entry in $script:JiraCache.Values) {
                ($entry.Expiry - (Get-Date)).TotalMinutes | Should -BeGreaterThan 59
                ($entry.Expiry - (Get-Date)).TotalMinutes | Should -BeLessOrEqual 60
            }
        }

        It 'reuses an empty <CommandName> catalogue for subsequent pipeline selectors' -ForEach @(
            @{ CommandName = 'Get-JiraField' }
            @{ CommandName = 'Get-JiraIssueType' }
        ) {
            Mock Invoke-WebRequest {
                $script:requests.Add($Uri)
                [PSCustomObject]@{
                    StatusCode       = 200
                    Content          = '[]'
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes('[]'))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                }
            }

            @('1', '2' | & $CommandName -Refresh -Connection $first).Count | Should -Be 0
            $requests.Count | Should -Be 1
        }
    }

    Describe 'Objects read from another site' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
            # The default unit fixture is https://jira.example.com; these objects come from there.
            $script:otherSite = New-TestJiraConnection -Name isolation-other-site -BaseUri https://other.example.com
            $script:foreignIssue = [AtlassianPS.JiraPS.Issue]@{
                Key        = 'TEST-1'
                RestUrl    = 'https://jira.example.com/rest/api/2/issue/10001'
                Attachment = @([AtlassianPS.JiraPS.Attachment]@{ Id = '1'; FileName = 'a.txt' })
                IssueLinks = @([AtlassianPS.JiraPS.IssueLink]@{ Id = 1 })
            }
            $script:foreignVersion = [AtlassianPS.JiraPS.Version]@{ Id = '1'; RestUrl = 'https://jira.example.com/rest/api/2/version/1' }
            $script:foreignGroup = [AtlassianPS.JiraPS.Group]@{ Name = 'jira-users'; RestUrl = 'https://jira.example.com/rest/api/2/group?groupname=jira-users' }
            $script:foreignUser = [AtlassianPS.JiraPS.User]@{ Name = 'jdoe'; RestUrl = 'https://jira.example.com/rest/api/2/user?username=jdoe' }
            $script:foreignAttachment = [AtlassianPS.JiraPS.Attachment]@{ Id = '1'; FileName = 'a.txt'; Self = 'https://jira.example.com/rest/api/2/attachment/1' }
            $script:foreignProject = [AtlassianPS.JiraPS.Project]@{ Id = '10000'; Key = 'TEST'; RestUrl = 'https://jira.example.com/rest/api/2/project/10000' }
            $script:localIssue = [AtlassianPS.JiraPS.Issue]@{ Key = 'OTHER-1'; RestUrl = 'https://other.example.com/rest/api/2/issue/20001' }
        }

        AfterAll {
            $otherSite | Disconnect-Jira
        }

        BeforeEach {
            Mock Invoke-WebRequest { throw 'Unexpected request.' }
        }

        It '<Command> rejects it before any request' -ForEach @(
            @{ Command = 'Remove-JiraIssueAttachment'; Invoke = { Remove-JiraIssueAttachment -Issue $foreignIssue -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Remove-JiraIssueAttachment from the pipeline'; Invoke = { $foreignIssue | Remove-JiraIssueAttachment -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Remove-JiraIssueLink'; Invoke = { Remove-JiraIssueLink -Issue $foreignIssue -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Move-JiraVersion -Version'; Invoke = { Move-JiraVersion -Version $foreignVersion -Position First -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Move-JiraVersion -After'; Invoke = { Move-JiraVersion -Version 2 -After $foreignVersion -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Remove-JiraVersion'; Invoke = { Remove-JiraVersion -Version $foreignVersion -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Set-JiraVersion -Version'; Invoke = { Set-JiraVersion -Version $foreignVersion -Name renamed -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Set-JiraVersion -Project'; Invoke = { Set-JiraVersion -Version 2 -Project $foreignProject -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Set-JiraIssue -FixVersion'; Invoke = { Set-JiraIssue -Issue $localIssue -FixVersion $foreignVersion -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Remove-JiraGroup'; Invoke = { Remove-JiraGroup -Group $foreignGroup -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Add-JiraGroupMember -Group'; Invoke = { Add-JiraGroupMember -Group $foreignGroup -User jdoe -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Add-JiraGroupMember -User'; Invoke = { Add-JiraGroupMember -Group jira-users -User $foreignUser -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Remove-JiraGroupMember'; Invoke = { Remove-JiraGroupMember -Group jira-users -User $foreignUser -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Save-JiraIssueAttachment'; Invoke = { Save-JiraIssueAttachment -Attachment $foreignAttachment -Path $TestDrive -Connection $otherSite } }
        ) {
            { & $Invoke } | Should -Throw '*does not belong to the selected connection endpoint*'
            Should -Invoke Invoke-WebRequest -Exactly 0
        }
    }
}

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
            $script:first = New-TestJiraConnection -Name isolation-first -PersonalAccessToken first-secret -Username validated-user
            $script:second = New-TestJiraConnection -Name isolation-second -PersonalAccessToken second-secret -Username validated-user
            Mock Invoke-WebRequest {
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
            Should -Invoke Invoke-WebRequest -Exactly 0
            $null = Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first

            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter {
                $Headers.Authorization -eq 'Bearer first-secret' -and
                [Object]::ReferenceEquals($WebSession, $first.GetWebSession())
            }
            $first.GetWebSession().Cookies.Count | Should -Be 1
            $first.GetAuthorizationHeader() | Should -Be 'Bearer first-secret'
            (Get-JiraConnection -Default).InstanceId | Should -Be $first.InstanceId
            $null = Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $second

            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Headers.Authorization -eq 'Bearer second-secret' }
            Should -Invoke Invoke-WebRequest -Exactly 2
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
                Should -Invoke Invoke-WebRequest -Exactly 0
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
            Should -Invoke Invoke-WebRequest -Exactly 2
            Should -Invoke Invoke-WebRequest -Exactly 2 -ParameterFilter {
                $Headers.Authorization -eq 'Bearer first-secret' -and
                [Object]::ReferenceEquals($WebSession, $first.GetWebSession())
            }
            (Get-JiraConnection -Default).InstanceId | Should -Be $second.InstanceId
            $first.GetAuthorizationHeader() | Should -Be 'Bearer first-secret'
        }

        It 'uses the explicit connection for a filter lookup and every search page' {
            $null = $second | Select-JiraConnection
            Mock Invoke-WebRequest {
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
            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/filter/12844' }
            Should -Invoke Invoke-WebRequest -Exactly 2 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/search' }
            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Uri.Query -match 'startAt=1' }
            Should -Invoke Invoke-WebRequest -Exactly 3
            Should -Invoke Invoke-WebRequest -Exactly 3 -ParameterFilter {
                $Headers.Authorization -eq 'Bearer first-secret' -and
                [Object]::ReferenceEquals($WebSession, $first.GetWebSession())
            }
            (Get-JiraConnection -Default).InstanceId | Should -Be $second.InstanceId
        }

        It 'rejects caller authentication headers before network access' {
            { Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first -Headers @{ Authorization = 'Bearer wrong' } } | Should -Throw
            { Invoke-JiraMethod -Uri '/rest/api/2/field' -Connection $first -Headers @{ Cookie = 'wrong' } } | Should -Throw
            Should -Invoke Invoke-WebRequest -Exactly 0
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
            Should -Invoke Invoke-WebRequest -Exactly 1

            (& $CommandName @Selector -Connection $second).Name | Should -Be 'fresh'
            (& $CommandName @Selector -Connection $first).Name | Should -Be 'original'
            Should -Invoke Invoke-WebRequest -Exactly 2

            (& $CommandName @Selector -Refresh -Connection $first).Name | Should -Be 'fresh'
            (& $CommandName @Selector -Connection $first).Name | Should -Be 'fresh'
            Should -Invoke Invoke-WebRequest -Exactly 3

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
                [PSCustomObject]@{
                    StatusCode       = 200
                    Content          = '[]'
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes('[]'))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                }
            }

            @('1', '2' | & $CommandName -Refresh -Connection $first).Count | Should -Be 0
            Should -Invoke Invoke-WebRequest -Exactly 1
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
            $script:foreignFilter = [AtlassianPS.JiraPS.Filter]@{ Id = '7'; Name = 'filter'; RestUrl = 'https://jira.example.com/rest/api/2/filter/7' }
            $script:foreignIssueType = [AtlassianPS.JiraPS.IssueType]@{ Id = 1; RestUrl = 'https://jira.example.com/rest/api/2/issuetype/1' }
            $script:foreignPriority = [AtlassianPS.JiraPS.Priority]@{ Id = 1; RestUrl = 'https://jira.example.com/rest/api/2/priority/1' }
            $script:foreignComponent = [AtlassianPS.JiraPS.Component]@{ Id = '1'; RestUrl = 'https://jira.example.com/rest/api/2/component/1' }
            $script:foreignLinkType = [AtlassianPS.JiraPS.IssueLinkType]@{ Id = '1'; RestUrl = 'https://jira.example.com/rest/api/2/issueLinkType/1' }
            $script:foreignTransition = [AtlassianPS.JiraPS.Transition]@{
                Id           = 11
                ResultStatus = [AtlassianPS.JiraPS.Status]@{ Id = 3; RestUrl = 'https://jira.example.com/rest/api/2/status/3' }
            }
            $script:otherCloud = New-TestJiraConnection -Name isolation-other-cloud -BaseUri https://other.atlassian.net -DeploymentType Cloud
            $script:localIssue = [AtlassianPS.JiraPS.Issue]@{ Key = 'OTHER-1'; RestUrl = 'https://other.example.com/rest/api/2/issue/20001' }
        }

        AfterAll {
            $otherSite, $otherCloud | Disconnect-Jira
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
            @{ Command = 'Add-JiraFilterPermission'; Invoke = { Add-JiraFilterPermission -Filter $foreignFilter -Type Global -Connection $otherSite -WhatIf } }
            @{ Command = 'Set-JiraFilter'; Invoke = { Set-JiraFilter -Filter $foreignFilter -Name renamed -Connection $otherSite -WhatIf } }
            @{ Command = 'Remove-JiraFilter'; Invoke = { Remove-JiraFilter -Filter $foreignFilter -Connection $otherSite -WhatIf } }
            @{ Command = 'Remove-JiraFilterPermission -All'; Invoke = { Remove-JiraFilterPermission -Filter $foreignFilter -All -Connection $otherSite -WhatIf } }
            @{ Command = 'New-JiraVersion -InputObject'; Invoke = { New-JiraVersion -InputObject $foreignVersion -Connection $otherSite -Confirm:$false } }
            @{ Command = 'New-JiraVersion -Project'; Invoke = { New-JiraVersion -Name v1 -Project $foreignProject -Connection $otherSite -Confirm:$false } }
            @{ Command = 'New-JiraIssue -Project'; Invoke = { New-JiraIssue -Project $foreignProject -IssueType 1 -Summary new -Connection $otherSite -Confirm:$false } }
            @{ Command = 'New-JiraIssue -IssueType'; Invoke = { New-JiraIssue -Project TEST -IssueType $foreignIssueType -Summary new -Connection $otherSite -Confirm:$false } }
            @{ Command = 'New-JiraIssue -Priority'; Invoke = { New-JiraIssue -Project TEST -IssueType 1 -Summary new -Priority $foreignPriority -Connection $otherSite -Confirm:$false } }
            @{ Command = 'New-JiraIssue -Assignee'; Invoke = { New-JiraIssue -Project TEST -IssueType 1 -Summary new -Assignee $foreignUser -Connection $otherSite -Confirm:$false } }
            @{ Command = 'New-JiraIssue -FixVersion'; Invoke = { New-JiraIssue -Project TEST -IssueType 1 -Summary new -FixVersion 2, $foreignVersion -Connection $otherSite -Confirm:$false } }
            @{ Command = 'New-JiraIssue -Components'; Invoke = { New-JiraIssue -Project TEST -IssueType 1 -Summary new -Components $foreignComponent -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Invoke-JiraIssueTransition -Transition'; Invoke = { Invoke-JiraIssueTransition -Issue $localIssue -Transition $foreignTransition -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Find-JiraFilter -Project'; Invoke = { Find-JiraFilter -Project $foreignProject -Connection $otherCloud } }
            @{ Command = 'Get-JiraComponent'; Invoke = { Get-JiraComponent -Project $foreignProject -Connection $otherSite } }
            @{ Command = 'Get-JiraFilter'; Invoke = { Get-JiraFilter -Filter $foreignFilter -Connection $otherSite } }
            @{ Command = 'Get-JiraFilterPermission'; Invoke = { Get-JiraFilterPermission -Filter $foreignFilter -Connection $otherSite } }
            @{ Command = 'Get-JiraGroup from the pipeline'; Invoke = { $foreignGroup | Get-JiraGroup -Connection $otherSite } }
            @{ Command = 'Get-JiraGroupMember'; Invoke = { Get-JiraGroupMember -Group $foreignGroup -Connection $otherSite } }
            @{ Command = 'Get-JiraIssue'; Invoke = { Get-JiraIssue -Issue $foreignIssue -Connection $otherSite } }
            @{ Command = 'Get-JiraIssue -Filter'; Invoke = { Get-JiraIssue -Filter $foreignFilter -Connection $otherSite } }
            @{ Command = 'Get-JiraIssueCreateMetadata'; Invoke = { Get-JiraIssueCreateMetadata -Project TEST -IssueType $foreignIssueType -Connection $otherSite } }
            @{ Command = 'Get-JiraIssueEditMetadata'; Invoke = { Get-JiraIssueEditMetadata -Issue $foreignIssue -Connection $otherSite } }
            @{ Command = 'Get-JiraIssueLinkType'; Invoke = { Get-JiraIssueLinkType -LinkType $foreignLinkType -Connection $otherSite } }
            @{ Command = 'Get-JiraIssueType'; Invoke = { Get-JiraIssueType -IssueType $foreignIssueType -Connection $otherSite } }
            @{ Command = 'Get-JiraProject'; Invoke = { Get-JiraProject -Project $foreignProject -Connection $otherSite } }
            @{ Command = 'Get-JiraStatus'; Invoke = { Get-JiraStatus -Status $foreignTransition.ResultStatus -Connection $otherSite } }
            @{ Command = 'Get-JiraUser'; Invoke = { Get-JiraUser -User $foreignUser -Connection $otherSite } }
            @{ Command = 'Get-JiraVersion -Version'; Invoke = { Get-JiraVersion -Version $foreignVersion -Connection $otherSite } }
            @{ Command = 'Get-JiraVersion -Project'; Invoke = { Get-JiraVersion -Project $foreignProject -Connection $otherSite } }
            @{ Command = 'Add-JiraIssueLink -InwardIssue'; Invoke = { Add-JiraIssueLink -IssueLink (New-JiraIssueLinkRequest -LinkType Blocks -FromIssue $foreignIssue -ToIssue OTHER-1) -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Add-JiraIssueLink -OutwardIssue'; Invoke = { Add-JiraIssueLink -IssueLink (New-JiraIssueLinkRequest -LinkType Blocks -FromIssue OTHER-1 -ToIssue $foreignIssue) -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Add-JiraIssueLink -Type'; Invoke = { Add-JiraIssueLink -IssueLink (New-JiraIssueLinkRequest -LinkType $foreignLinkType -FromIssue OTHER-1 -ToIssue OTHER-2) -Connection $otherSite -Confirm:$false } }
            @{ Command = 'Add-JiraIssueLink with projected issues'; Invoke = { Add-JiraIssueLink -IssueLink ([PSCustomObject]@{ type = 'Blocks'; inwardIssue = 'OTHER-1'; outwardIssue = ($foreignIssue | Select-Object Key, RestUrl) }) -Connection $otherSite -Confirm:$false } }
        ) {
            { & $Invoke } | Should -Throw '*does not belong to the selected connection endpoint*'
            Should -Invoke Invoke-WebRequest -Exactly 0
        }

        It 'rejects <Shape> issue before any request' -ForEach @(
            @{ Shape = 'a projected'; Convert = { $foreignIssue | Select-Object Key, RestUrl } }
            @{ Shape = 'a CLIXML'; Convert = { [Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($foreignIssue)) } }
        ) {
            $converted = & $Convert

            { $converted | Remove-JiraIssue -Connection $otherSite -Confirm:$false } | Should -Throw '*does not belong to the selected connection endpoint*'
            { Remove-JiraIssue -Issue $converted -Connection $otherSite -Confirm:$false } | Should -Throw '*does not belong to the selected connection endpoint*'
            { $converted | Get-JiraIssue -Connection $otherSite } | Should -Throw '*does not belong to the selected connection endpoint*'
            Should -Invoke Invoke-WebRequest -Exactly 0
        }

        It 'does not use the ID of <Shape> as an issue ID' -ForEach @(
            @{ Shape = 'a version'; Convert = { $foreignVersion } }
            @{ Shape = 'a version from the selected site'; Convert = { [AtlassianPS.JiraPS.Version]@{ Id = '1'; RestUrl = 'https://other.example.com/rest/api/2/version/1' } } }
            @{ Shape = 'a projected version'; Convert = { $foreignVersion | Select-Object Id } }
            @{ Shape = 'a CLIXML version'; Convert = { [Management.Automation.PSSerializer]::Deserialize([Management.Automation.PSSerializer]::Serialize($foreignVersion)) } }
            @{ Shape = 'a raw version response'; Convert = { [PSCustomObject]@{ id = '1'; name = 'v1'; self = 'https://other.example.com/rest/api/2/version/1' } } }
            @{ Shape = 'a raw comment response'; Convert = { [PSCustomObject]@{ id = '1'; self = 'https://other.example.com/rest/api/2/issue/10/comment/1' } } }
            @{ Shape = 'a JSON version'; Convert = { [AtlassianPS.JiraPS.Version]@{ Id = '1'; RestUrl = 'https://other.example.com/rest/api/2/version/1' } | ConvertTo-Json | ConvertFrom-Json } }
            @{ Shape = 'a process'; Convert = { Get-Process -Id $PID } }
        ) {
            $converted = & $Convert

            { Remove-JiraIssue -Issue $converted -Connection $otherSite -Confirm:$false } | Should -Throw '*Cannot*AtlassianPS.JiraPS.Issue*'
            { $converted | Remove-JiraIssue -Connection $otherSite -Confirm:$false -ErrorAction Stop } | Should -Throw '*Cannot*AtlassianPS.JiraPS.Issue*'
            { Get-JiraIssue -Issue $converted -Connection $otherSite } | Should -Throw '*Cannot*AtlassianPS.JiraPS.Issue*'
            { $converted | Get-JiraIssue -Connection $otherSite -ErrorAction Stop } | Should -Throw '*Cannot*AtlassianPS.JiraPS.Issue*'
            $converted | Get-JiraIssue -Connection $otherSite -ErrorAction SilentlyContinue | Remove-JiraIssue -Connection $otherSite -Confirm:$false
            Should -Invoke Invoke-WebRequest -Exactly 0
        }

        It 'does not use the ID of a filter permission as an issue link ID' {
            $permission = [AtlassianPS.JiraPS.FilterPermission]@{ Id = 5; Type = 'GLOBAL' }

            { Remove-JiraIssueLink -IssueLink $permission -Connection $otherSite -Confirm:$false } | Should -Throw
            { $permission | Remove-JiraIssueLink -Connection $otherSite -Confirm:$false -ErrorAction Stop } | Should -Throw
            Should -Invoke Invoke-WebRequest -Exactly 0
        }
    }

    Describe 'Objects without a URL of their own' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
            $script:sourceAccount = New-TestJiraConnection -Name origin-source -BaseUri https://source.atlassian.net -DeploymentType Cloud
            $script:secondAccount = New-TestJiraConnection -Name origin-second-account -BaseUri https://source.atlassian.net -DeploymentType Cloud -PersonalAccessToken second
            $script:gateway = New-TestJiraConnection -Name origin-gateway -BaseUri https://api.atlassian.com/ex/jira/cloud-1 -SiteUri https://source.atlassian.net -CloudId cloud-1 -DeploymentType Cloud
            $script:otherSite = New-TestJiraConnection -Name origin-other -BaseUri https://other.atlassian.net -DeploymentType Cloud

            $script:readIssueLink = { param($Connection) Get-JiraIssueLink -IssueLink 1 -Connection $Connection }
            $script:readEmbeddedIssueLink = { param($Connection) (Get-JiraIssue -Issue TEST-1 -Connection $Connection).IssueLinks[0] }
            $script:readPermission = { param($Connection) Get-JiraFilterPermission -Filter 7 -Connection $Connection }
            $script:readGroup = { param($Connection) Get-JiraGroup -GroupName jira-users -Connection $Connection }
            $script:readAddedGroup = { param($Connection) Add-JiraGroupMember -Group jira-users -User user-1 -PassThru -Connection $Connection -Confirm:$false }
            $script:readField = { param($Connection) Get-JiraField -Field summary -Connection $Connection }
            $script:reuseField = { param($InputObject, $Connection) $InputObject | Get-JiraField -Connection $Connection }
            $script:removeIssueLink = { param($InputObject, $Connection) $InputObject | Remove-JiraIssueLink -Connection $Connection -Confirm:$false }
            $script:removePermission = { param($InputObject, $Connection) Remove-JiraFilterPermission -Filter 7 -Permission $InputObject -Connection $Connection -Confirm:$false }
            $script:removeGroup = { param($InputObject, $Connection) $InputObject | Remove-JiraGroup -Connection $Connection -Confirm:$false }
        }

        AfterAll {
            $sourceAccount, $secondAccount, $gateway, $otherSite | Disconnect-Jira
        }

        BeforeEach {
            $script:writes = [Collections.Generic.List[Uri]]::new()
            $script:requestCount = 0
            Mock Invoke-WebRequest {
                $script:requestCount++
                if ($Method -eq 'Delete') { $script:writes.Add($Uri) }
                $base = $Uri.AbsoluteUri -replace '/rest/.*'
                $payload = switch -Regex ($Uri.AbsolutePath) {
                    '/field$' { @{ id = 'summary'; name = 'Summary' }; break }
                    '/issueLink/1$' { @{ id = '1' }; break }
                    '/issue/TEST-1$' { @{ id = '9'; key = 'TEST-1'; self = "$base/rest/api/2/issue/9"; fields = @{ issuelinks = @(@{ id = '1' }) } }; break }
                    '/filter/7/permission' { @{ id = 5; type = 'global' }; break }
                    '/filter/7$' { @{ id = '7'; name = 'filter'; self = "$base/rest/api/2/filter/7" }; break }
                    '/group/bulk$' { @{ isLast = $true; total = 1; startAt = 0; maxResults = 50; values = @(@{ name = 'jira-users'; groupId = 'group-1' }) }; break }
                    '/group/member$' { @{ isLast = $true; total = 0; startAt = 0; maxResults = 50; values = @() }; break }
                    '/group/user$' { @{ name = 'jira-users'; groupId = 'group-1' }; break }
                    '/user$' { @{ accountId = 'user-1'; self = "$base/rest/api/3/user?accountId=user-1" }; break }
                    default { @{} }
                }
                $content = ConvertTo-Json -InputObject $payload -Depth 6
                [PSCustomObject]@{
                    StatusCode       = 200
                    Content          = $content
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($content))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                }
            }
        }

        It 'rejects <Name> from another site before any request' -ForEach @(
            @{ Name = 'a field'; Read = 'readField'; Use = 'reuseField' }
            @{ Name = 'an issue link'; Read = 'readIssueLink'; Use = 'removeIssueLink' }
            @{ Name = 'a link embedded in an issue'; Read = 'readEmbeddedIssueLink'; Use = 'removeIssueLink' }
            @{ Name = 'a filter permission'; Read = 'readPermission'; Use = 'removePermission' }
            @{ Name = 'a Cloud group'; Read = 'readGroup'; Use = 'removeGroup' }
            @{ Name = 'a group returned by Add-JiraGroupMember'; Read = 'readAddedGroup'; Use = 'removeGroup' }
        ) {
            $item = & (Get-Variable $Read -ValueOnly) $sourceAccount
            $item | Should -Not -BeNullOrEmpty
            $script:requestCount = 0

            { & (Get-Variable $Use -ValueOnly) $item $otherSite } | Should -Throw '*does not belong to the selected connection endpoint*'
            $requestCount | Should -Be 0
        }

        It 'accepts a field through another connection to the same site' {
            foreach ($pair in @(@($sourceAccount, $secondAccount), @($sourceAccount, $gateway), @($gateway, $sourceAccount))) {
                $field = & $readField $pair[0]

                (& $reuseField $field $pair[1]).Id | Should -Be 'summary'
            }
        }

        It 'rejects a group from a nested installation on the same host' {
            $group = [AtlassianPS.JiraPS.Group]@{ Name = 'jira-users'; SourceUri = 'https://source.atlassian.net/jira' }

            { $group | Remove-JiraGroup -Connection $sourceAccount -Confirm:$false } | Should -Throw '*selected connection endpoint*'
            $requestCount | Should -Be 0
        }

        It 'accepts <Name> through another connection to the same site' -ForEach @(
            @{ Name = 'an issue link'; Read = 'readIssueLink'; Remove = 'removeIssueLink' }
            @{ Name = 'a filter permission'; Read = 'readPermission'; Remove = 'removePermission' }
            @{ Name = 'a Cloud group'; Read = 'readGroup'; Remove = 'removeGroup' }
        ) {
            foreach ($pair in @(@($sourceAccount, $secondAccount), @($sourceAccount, $gateway), @($gateway, $sourceAccount))) {
                $writes.Clear()
                $item = & (Get-Variable $Read -ValueOnly) $pair[0]

                $null = & (Get-Variable $Remove -ValueOnly) $item $pair[1]

                $writes.Count | Should -Be 1
                $writes[0].AbsoluteUri | Should -BeLike "$($pair[1].BaseUri.AbsoluteUri.TrimEnd('/'))/*"
            }
        }
    }

    Describe 'Data Center site that reports another address' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
        }

        BeforeEach {
            # Reads the reported addresses from script variables: null leaves the property out of the response.
            $script:selfAddress = 'https://jira.example.com/tracker'
            $script:baseUrl = 'https://jira.example.com/tracker'
            Mock Invoke-WebRequest {
                $payload = switch -Regex ($Uri.AbsolutePath) {
                    '/serverInfo$' { @{ deploymentType = 'Server'; baseUrl = $script:baseUrl }; break }
                    '/myself$' { @{ name = 'jdoe'; self = if ($script:selfAddress) { "$script:selfAddress/rest/api/2/user?username=jdoe" } }; break }
                    '/field$' { @{ id = 'summary'; name = 'Summary' }; break }
                    default { @{ id = '9'; key = 'TEST-1'; self = "$script:selfAddress/rest/api/2/issue/9"; fields = @{ summary = 'Test' } } }
                }
                $content = ConvertTo-Json -InputObject $payload -Depth 6
                [PSCustomObject]@{
                    StatusCode       = 200
                    Content          = $content
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($content))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                }
            }
        }

        AfterEach {
            Get-JiraConnection | Where-Object Name -Like 'reported-*' | Disconnect-Jira
        }

        It 'accepts its own objects and sends every request to the endpoint' {
            $connection = Connect-Jira -Name reported-forward -Uri http://localhost:8080 -PersonalAccessToken sentinel-token

            Get-JiraIssue -Key TEST-1 -Connection $connection | Set-JiraIssue -Summary 'Updated' -Connection $connection
            Set-JiraIssue -Issue TEST-1 -Summary 'Updated' -Connection $connection

            Should -Invoke Invoke-WebRequest -Exactly 2 -ParameterFilter { $Method -eq 'Put' }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.Authority -ne 'localhost:8080' }
        }

        It 'accepts its own objects when <Endpoint> and the reported <Site> share a host' -ForEach @(
            @{ Endpoint = 'https://jira.example.com'; Site = 'https://jira.example.com/tracker' }
            @{ Endpoint = 'https://jira.example.com/tracker'; Site = 'https://jira.example.com' }
        ) {
            $script:selfAddress = $Site
            $connection = Connect-Jira -Name reported-overlap -Uri $Endpoint -PersonalAccessToken sentinel-token

            Get-JiraIssue -Key TEST-1 -Connection $connection | Set-JiraIssue -Summary 'Updated' -Connection $connection

            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Method -eq 'Put' }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { -not $Uri.AbsoluteUri.StartsWith("$Endpoint/rest/") }
        }

        It 'learns the address from <Source>' -ForEach @(
            @{ Source = 'the self link when it differs from baseUrl'; SelfAddress = 'http://jira.internal:8080'; BaseUrl = 'https://jira.example.com'; Authentication = @{ PersonalAccessToken = 'sentinel-token' }; SiteUri = 'http://jira.internal:8080/' }
            @{ Source = 'baseUrl without a self link'; SelfAddress = $null; BaseUrl = 'https://jira.example.com/tracker'; Authentication = @{ PersonalAccessToken = 'sentinel-token' }; SiteUri = 'https://jira.example.com/tracker' }
            @{ Source = 'baseUrl for an anonymous connection'; SelfAddress = $null; BaseUrl = 'https://jira.example.com'; Authentication = @{ Anonymous = $true }; SiteUri = 'https://jira.example.com/' }
            @{ Source = 'the endpoint when Jira reports nothing usable'; SelfAddress = $null; BaseUrl = 'not a URL'; Authentication = @{ PersonalAccessToken = 'sentinel-token' }; SiteUri = 'http://localhost:8080/' }
            @{ Source = 'the endpoint when the reported address holds user information'; SelfAddress = $null; BaseUrl = 'https://user:secret@jira.example.com'; Authentication = @{ PersonalAccessToken = 'sentinel-token' }; SiteUri = 'http://localhost:8080/' }
        ) {
            $script:selfAddress = $SelfAddress
            $script:baseUrl = $BaseUrl

            $connection = Connect-Jira -Name reported-source -Uri http://localhost:8080 @Authentication

            $connection.SiteUri.AbsoluteUri | Should -Be $SiteUri
            $connection.BaseUri.AbsoluteUri | Should -Be 'http://localhost:8080/'
        }

        It 'still rejects objects from any other site' {
            $connection = Connect-Jira -Name reported-foreign -Uri http://localhost:8080 -PersonalAccessToken sentinel-token
            $foreign = [AtlassianPS.JiraPS.Version]@{ Id = '1'; RestUrl = 'https://other.example.com/rest/api/2/version/1' }

            { Remove-JiraVersion -Version $foreign -Connection $connection -Confirm:$false } | Should -Throw -ErrorId 'JiraObjectOrigin.OtherConnection'
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.AbsolutePath -notmatch '/(serverInfo|myself)$' }
        }

        It 'does not pass a field of a copied Jira off as one of the site it was copied from' {
            $copy = Connect-Jira -Name reported-copy -Uri https://staging.example.com -PersonalAccessToken sentinel-token
            $production = Connect-Jira -Name reported-production -Uri https://jira.example.com/tracker -PersonalAccessToken sentinel-token
            $field = Get-JiraField -Field summary -Connection $copy

            { $field | Get-JiraField -Connection $production } | Should -Throw '*does not belong to the selected connection endpoint*'
            ($field | Get-JiraField -Connection $copy).Id | Should -Be 'summary'
        }
    }
}

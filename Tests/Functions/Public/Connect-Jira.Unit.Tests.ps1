#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Connect-Jira' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:moduleToTest = Initialize-TestEnvironment
        }

        BeforeEach {
            $script:previousDefault = Get-JiraConnection -Default
            Mock Invoke-JiraRequest {
                if ($Uri -eq '/rest/api/2/serverInfo') {
                    return [PSCustomObject]@{
                        version        = '11.0'
                        deploymentType = 'Server'
                    }
                }
                if ($Uri -eq '/rest/api/2/myself') { return [PSCustomObject]@{ name = 'validated-user' } }
                throw 'Unexpected validation request.'
            }
        }

        AfterEach {
            Get-JiraConnection | Where-Object Name -Like 'contract-*' | Disconnect-Jira
            if ($script:previousDefault -and $script:previousDefault.State -eq 'Active') {
                $script:previousDefault | Select-JiraConnection | Out-Null
            }
        }

        It 'validates the product and identity before registering and preserves the default' {
            $first = Connect-Jira -Name contract-first -Uri https://jira.example.com -PersonalAccessToken first
            $second = Connect-Jira -Name contract-second -Uri https://jira.example.com -PersonalAccessToken second -Default

            $first | Should -BeOfType ([AtlassianPS.Connection])
            $first.Username | Should -Be 'validated-user'
            (Get-JiraConnection -Default).InstanceId | Should -Be $second.InstanceId
            $first.GetAuthorizationHeader() | Should -Be 'Bearer first'
            $second.GetAuthorizationHeader() | Should -Be 'Bearer second'
        }

        Context 'when Jira names another address in its links' {
            BeforeEach {
                Mock Invoke-JiraRequest {
                    if ($Uri -eq '/rest/api/2/serverInfo') { return [PSCustomObject]@{ version = '11.0'; deploymentType = 'Server' } }
                    $site = if ($RequestContext.BaseUri.Host -like 'copy*') { 'https://original.example.com' } else { $RequestContext.BaseUri.AbsoluteUri.TrimEnd('/') }
                    [PSCustomObject]@{ name = 'validated-user'; self = "$site/rest/api/2/user?username=validated-user" }
                }
            }

            It 'warns that objects of <First> and <Second> cannot be told apart' -ForEach @(
                @{ First = 'https://original.example.com'; Second = 'https://copy.example.com' }
                @{ First = 'https://copy.example.com'; Second = 'https://original.example.com' }
                @{ First = 'https://copy.example.com'; Second = 'https://copy2.example.com' }
            ) {
                $null = Connect-Jira -Name contract-first -Uri $First -PersonalAccessToken first -WarningVariable firstWarnings -WarningAction SilentlyContinue
                $connection = Connect-Jira -Name contract-second -Uri $Second -PersonalAccessToken second -WarningVariable secondWarnings -WarningAction SilentlyContinue

                $connection.State | Should -Be 'Active'
                $firstWarnings | Should -BeNullOrEmpty
                $secondWarnings.Count | Should -Be 1
                $secondWarnings[0].Message | Should -BeLike "*'contract-second' and 'contract-first'*-Connection*"
            }

            It 'does not warn about <Case>' -ForEach @(
                @{ Case = 'two accounts on one site'; Second = 'https://original.example.com' }
                @{ Case = 'separate sites'; Second = 'https://other.example.com' }
            ) {
                $null = Connect-Jira -Name contract-first -Uri https://original.example.com -PersonalAccessToken first
                $null = Connect-Jira -Name contract-second -Uri $Second -PersonalAccessToken second -WarningVariable warnings -WarningAction SilentlyContinue

                $warnings | Should -BeNullOrEmpty
            }
        }

        It 'connects to piped profiles with the supplied authentication and names each connection after its profile' {
            Add-AtlassianServerConfiguration -Name contract-saved -Type Jira -Uri https://jira.example.com/jira
            Add-AtlassianServerConfiguration -Name contract-other -Type Jira -Uri https://other.example.com

            try {
                $connections = @(Get-AtlassianServerConfiguration -Name contract-saved, contract-other | Connect-Jira -PersonalAccessToken supplied-token)

                $connections.Name | Should -Be @('contract-saved', 'contract-other')
                $connections[0].BaseUri.AbsoluteUri | Should -Be 'https://jira.example.com/jira'
                $connections[1].BaseUri.AbsoluteUri | Should -Be 'https://other.example.com/'
                $connections[0].GetAuthorizationHeader() | Should -Be 'Bearer supplied-token'
                $connections[0].Username | Should -Be 'validated-user'
            }
            finally {
                Remove-AtlassianServerConfiguration -Name contract-saved, contract-other -Confirm:$false
            }
        }

        It 'rejects a piped profile of another product before any request' {
            Add-AtlassianServerConfiguration -Name contract-wiki -Type Confluence -Uri https://wiki.example.com

            try {
                { Get-AtlassianServerConfiguration -Name contract-wiki | Connect-Jira -Anonymous } |
                    Should -Throw -ExpectedMessage "*'contract-wiki' is not a Jira server*" -ErrorId 'JiraConnection.WrongProduct,Connect-Jira'
                { Get-AtlassianServerConfiguration -Name contract-wiki | Connect-Jira -PersonalAccessToken secret } |
                    Should -Throw -ErrorId 'JiraConnection.WrongProduct,Connect-Jira'
                $exported = [System.Management.Automation.PSSerializer]::Serialize((Get-AtlassianServerConfiguration -Name contract-wiki))
                { [System.Management.Automation.PSSerializer]::Deserialize($exported) | Connect-Jira -PersonalAccessToken secret } |
                    Should -Throw -ErrorId 'JiraConnection.WrongProduct,Connect-Jira'
                Should -Invoke Invoke-JiraRequest -Times 0 -Exactly
            }
            finally {
                Remove-AtlassianServerConfiguration -Name contract-wiki -Confirm:$false
            }
        }

        It 'rejects a projected profile of another product before any request: <Type>' -ForEach @(
            @{ Type = 'Confluence' }
            @{ Type = [AtlassianPS.ServerType]::CONFLUENCE }
            @{ Type = [Int][AtlassianPS.ServerType]::CONFLUENCE }
        ) {
            $projected = [PSCustomObject]@{ Name = 'contract-wiki'; Uri = 'https://wiki.example.com'; Type = $Type }

            { $projected | Connect-Jira -PersonalAccessToken secret } |
                Should -Throw -ErrorId 'JiraConnection.WrongProduct,Connect-Jira'
            { $projected | Select-Object Name, Uri, Type | Connect-Jira -PersonalAccessToken secret } |
                Should -Throw -ErrorId 'JiraConnection.WrongProduct,Connect-Jira'
            Should -Invoke Invoke-JiraRequest -Times 0 -Exactly
        }

        It 'accepts a projected Jira profile: <Type>' -ForEach @(
            @{ Type = 'Jira' }
            @{ Type = [AtlassianPS.ServerType]::JIRA }
            @{ Type = [Int][AtlassianPS.ServerType]::JIRA }
        ) {
            $projected = [PSCustomObject]@{ Name = 'contract-projected'; Uri = 'https://jira.example.com'; Type = $Type }

            ($projected | Connect-Jira -PersonalAccessToken token).Name | Should -Be 'contract-projected'
        }

        It 'applies the headers of a piped profile to its own connection only' {
            Add-AtlassianServerConfiguration -Name contract-routed -Type Jira -Uri https://jira.example.com/jira -Headers @{ 'X-Route' = 'blue' }
            $saved = Get-AtlassianServerConfiguration -Name contract-routed
            $plain = [PSCustomObject]@{ Name = 'contract-plain'; Uri = 'https://jira.example.com'; Type = 'Jira' }

            try {
                $connections = @($saved, $plain | Connect-Jira -PersonalAccessToken token)
                $unpiped = $saved | ForEach-Object { Connect-Jira -Name contract-unpiped -Uri https://jira.example.com -PersonalAccessToken token }

                $connections[0].GetRequestHeaders('https://jira.example.com/jira/rest/api/2/myself')['x-route'] | Should -Be 'blue'
                $connections[0].GetRequestHeaders('https://other.example.com/rest/api/2/myself').Count | Should -Be 0
                $connections[1].GetRequestHeaders('https://jira.example.com/rest/api/2/myself').Count | Should -Be 0
                $unpiped.GetRequestHeaders('https://jira.example.com/rest/api/2/myself').Count | Should -Be 0
                Should -Invoke Invoke-JiraRequest -Times 6 -Exactly
            }
            finally {
                Remove-AtlassianServerConfiguration -Name contract-routed -Confirm:$false
            }
        }

        It 'allows a different URI for a saved profile without headers' {
            Add-AtlassianServerConfiguration -Name contract-empty -Type Jira -Uri https://jira.example.com
            try {
                $connection = Get-AtlassianServerConfiguration -Name contract-empty | Connect-Jira -Uri https://other.example.com -PersonalAccessToken token
                $connection.BaseUri.Host | Should -Be 'other.example.com'
                $connection.GetRequestHeaders($connection.BaseUri).Count | Should -Be 0
            }
            finally {
                Remove-AtlassianServerConfiguration -Name contract-empty -Confirm:$false
            }
        }

        It 'rejects profile headers for another URI before any request' {
            Add-AtlassianServerConfiguration -Name contract-routed -Type Jira -Uri https://jira.example.com -Headers @{ 'X-Route' = 'blue' }

            try {
                { Get-AtlassianServerConfiguration -Name contract-routed | Connect-Jira -Uri https://other.example.com -PersonalAccessToken token } |
                    Should -Throw -ExpectedMessage "*'contract-routed' apply only to its own URI*" -ErrorId 'JiraConnection.ForeignHeaders,Connect-Jira'
                Should -Invoke Invoke-JiraRequest -Times 0 -Exactly
            }
            finally {
                Remove-AtlassianServerConfiguration -Name contract-routed -Confirm:$false
            }
        }

        Context 'with a saved credential' {
            BeforeAll {
                $password = [SecureString]::new()
                'secret'.ToCharArray() | ForEach-Object { $password.AppendChar($_) }
                $script:userCredential = [PSCredential]::new('admin', $password)
            }

            BeforeEach {
                Mock Get-Credential { throw 'Unexpected prompt.' }
                $script:configuration = Get-Module AtlassianPS.Configuration
                $script:originalCredentialFile = & $configuration { $script:CredentialFile }
                & $configuration { $script:CredentialFile = $args[0] } (Join-Path $TestDrive "$([Guid]::NewGuid())/credentials.psd1")
            }

            AfterEach {
                & $configuration { $script:CredentialFile = $args[0] } $originalCredentialFile
            }

            It 'connects again without authentication after -SaveCredential: <Mode>' -ForEach @(
                @{ Mode = 'ApiToken'; Authentication = @{ EmailAddress = 'me@example.com'; ApiToken = 'secret' } }
                @{ Mode = 'PersonalAccessToken'; Authentication = @{ PersonalAccessToken = 'secret' } }
                @{ Mode = 'Credential'; Authentication = $null }
            ) {
                if ($Mode -eq 'Credential') { $Authentication = @{ Credential = $userCredential } }
                Mock Resolve-JiraEndpoint { @{ SiteUri = $Uri; BaseUri = $Uri; CloudId = $null } }
                $first = Connect-Jira https://jira.example.com/jira -Name contract-kept @Authentication -SaveCredential -WarningAction SilentlyContinue
                $header = $first.GetAuthorizationHeader()
                Disconnect-Jira contract-kept

                $second = Connect-Jira https://jira.example.com/jira/ -Name contract-kept

                $second.AuthenticationMode | Should -Be $Mode
                $second.GetAuthorizationHeader() | Should -BeExactly $header
            }

            It 'saves nothing without -SaveCredential' {
                $null = Connect-Jira https://jira.example.com -Name contract-plain -PersonalAccessToken secret

                AtlassianPS.Configuration\Get-AtlassianSavedCredential -Name contract-plain | Should -BeNullOrEmpty
            }

            It 'saves nothing that Jira rejected' {
                Mock Invoke-JiraRequest { throw 'Rejected.' }

                { Connect-Jira https://jira.example.com -Name contract-rejected -PersonalAccessToken secret -SaveCredential } | Should -Throw 'Rejected.'

                AtlassianPS.Configuration\Get-AtlassianSavedCredential -Name contract-rejected | Should -BeNullOrEmpty
            }

            It 'prompts instead of using the credential of another <Case>' -ForEach @(
                @{ Case = 'address'; Uri = 'https://other.example.com'; Name = 'contract-kept' }
                @{ Case = 'path on the same host'; Uri = 'https://jira.example.com/other'; Name = 'contract-kept' }
                @{ Case = 'name'; Uri = 'https://jira.example.com/jira'; Name = 'contract-else' }
            ) {
                $null = Connect-Jira https://jira.example.com/jira -Name contract-kept -PersonalAccessToken secret -SaveCredential -WarningAction SilentlyContinue
                Disconnect-Jira contract-kept
                Mock Get-Credential { $userCredential }

                $connection = Connect-Jira $Uri -Name $Name

                $connection.AuthenticationMode | Should -Be 'Credential'
                Should -Invoke Get-Credential -Exactly 1 -ParameterFilter { $Message -like "*'$Name' at $Uri*" }
            }

            It 'prefers supplied authentication over the saved credential' {
                $null = Connect-Jira https://jira.example.com -Name contract-kept -PersonalAccessToken saved -SaveCredential -WarningAction SilentlyContinue

                (Connect-Jira https://jira.example.com -Name contract-kept -PersonalAccessToken supplied).GetAuthorizationHeader() | Should -Be 'Bearer supplied'
                (Connect-Jira https://jira.example.com -Name contract-kept).GetAuthorizationHeader() | Should -Be 'Bearer saved'
            }

            It 'does not use the saved credential for an explicit null' {
                $null = Connect-Jira https://jira.example.com -Name contract-kept -PersonalAccessToken saved -SaveCredential -WarningAction SilentlyContinue

                { Connect-Jira https://jira.example.com -Name contract-kept -Credential $null } | Should -Throw

                Should -Invoke Invoke-JiraRequest -Exactly 2
            }

            It 'saves the credential before the pipeline continues' {
                $null = Connect-Jira https://jira.example.com -Name contract-kept -PersonalAccessToken saved -SaveCredential -WarningAction SilentlyContinue | Select-Object -First 1
                Connect-Jira https://jira.example.com -Name contract-piped -PersonalAccessToken saved -SaveCredential -WarningAction SilentlyContinue | Disconnect-Jira

                (AtlassianPS.Configuration\Get-AtlassianSavedCredential).Name | Should -Be 'contract-kept', 'contract-piped'
            }

            It 'uses the credential of each piped profile' {
                $sites = 'one', 'two' | ForEach-Object { [PSCustomObject]@{ Name = "contract-$_"; Uri = "https://$_.example.com"; Type = 'Jira' } }
                foreach ($site in $sites) { $null = $site | Connect-Jira -PersonalAccessToken $site.Name -SaveCredential -WarningAction SilentlyContinue }
                Get-JiraConnection | Where-Object Name -Like 'contract-*' | Disconnect-Jira

                $connections = @($sites | Connect-Jira)

                $connections.ForEach({ $_.GetAuthorizationHeader() }) | Should -Be 'Bearer contract-one', 'Bearer contract-two'
            }

            It 'keeps the connection open when the credential cannot be saved' {
                $null = Connect-Jira https://jira.example.com -Name contract-kept -PersonalAccessToken secret -SaveCredential -WarningAction SilentlyContinue
                Disconnect-Jira contract-kept

                $connection = Connect-Jira https://other.example.com -Name contract-kept -PersonalAccessToken secret -SaveCredential -ErrorVariable problems -ErrorAction SilentlyContinue

                $connection.State | Should -Be 'Active'
                $problems[-1].Exception.Message | Should -BeLike '*already saved for https://jira.example.com/*'
            }
        }

        It 'names the connection after the URI host by default' {
            $connection = Connect-Jira https://contract-host.example.com -PersonalAccessToken token

            $connection.Name | Should -Be 'contract-host.example.com'
        }

        It 'replaces the connection when the same user connects again' {
            $old = Connect-Jira https://jira.example.com -Name contract-renewed -PersonalAccessToken old -Default

            $new = Connect-Jira https://jira.example.com -Name contract-renewed -PersonalAccessToken new

            $old.State | Should -Be 'Disconnected'
            (Get-JiraConnection -Name contract-renewed).InstanceId | Should -Be $new.InstanceId
            (Get-JiraConnection -Default).InstanceId | Should -Be $new.InstanceId
            $new.GetAuthorizationHeader() | Should -Be 'Bearer new'
        }

        It 'rejects a name that is in use for another site before any request' {
            $null = New-TestJiraConnection -Name contract-taken

            { Connect-Jira https://other.example.com -Name CONTRACT-TAKEN -Anonymous } |
                Should -Throw -ExpectedMessage "*named 'contract-taken' already exists*" -ErrorId 'JiraConnection.NewCandidate,Connect-Jira'
            Should -Invoke Invoke-JiraRequest -Times 0 -Exactly
        }

        It 'does not register or change defaults after anonymous metadata with failed identity validation' {
            Mock Invoke-JiraRequest {
                [PSCustomObject]@{
                    version        = '11.0'
                    deploymentType = 'Server'
                }
            }
            $before = (Get-JiraConnection -Default).InstanceId

            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -PersonalAccessToken sentinel -Default } | Should -Throw '*identity*'
            Get-JiraConnection -Name contract-invalid -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-JiraConnection -Default).InstanceId | Should -Be $before
        }

        It 'preserves metadata transport failures without registering a connection' {
            Mock Invoke-JiraRequest { Write-Error 'Metadata transport failed.' }
            $before = (Get-JiraConnection -Default).InstanceId

            { Connect-Jira -Name contract-transport -Uri https://jira.example.com -Anonymous } | Should -Throw '*Metadata transport failed*'

            Get-JiraConnection -Name contract-transport -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-JiraConnection -Default).InstanceId | Should -Be $before
        }

        It 'rejects invalid authentication before HTTP' {
            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -PersonalAccessToken '' } | Should -Throw
            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -EmailAddress ' ' -ApiToken token } | Should -Throw '*requires EmailAddress*'
            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -EmailAddress 'me@example.com' } | Should -Throw '*Token must be*'
            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -EmailAddress 'me@example.com' -ApiToken @('token') } | Should -Throw '*Token must be*'
            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -PersonalAccessToken @('token') } | Should -Throw '*Token must be*'
            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -Anonymous -PersonalAccessToken token } | Should -Throw
            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -Anonymous:$false } | Should -Throw '*Supply -Anonymous*'
            { Connect-Jira -Name contract-invalid -Uri ftp://jira.example.com -Anonymous } | Should -Throw '*absolute HTTP(S) URI*'
            Should -Invoke Invoke-JiraRequest -Times 0 -Exactly
        }

        It "rejects '<Uri>' without repeating it" -ForEach @(
            @{ Uri = 'https://user:sentinel@example.com' }
            @{ Uri = 'https://example.com?token=sentinel' }
            # PowerShell cannot convert these to [Uri] and would quote them in its own error.
            @{ Uri = 'https://user:sentinel@' }
            @{ Uri = 'https://user:sentinel@bad host' }
        ) {
            $failures = @(
                { Connect-Jira -Uri $Uri -Anonymous } | Should -Throw -PassThru
                { [PSCustomObject]@{ Uri = $Uri } | Connect-Jira -Anonymous -ErrorAction Stop } | Should -Throw -PassThru
            )

            $failures | Should -HaveCount 2
            $failures[0].Exception.Message | Should -Match 'absolute HTTP\(S\) URI'
            $failures.Exception.Message | Should -Not -Match 'sentinel'
            Should -Invoke Invoke-JiraRequest -Times 0 -Exactly
        }

        It 'rejects wrong-product metadata before registration' {
            Mock Invoke-JiraRequest { [PSCustomObject]@{ product = 'Confluence' } }

            { Connect-Jira -Name contract-invalid -Uri https://jira.example.com -Anonymous } | Should -Throw '*Jira server information*'
        }
    }

    Describe 'Connect-Jira request paths' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            function script:New-ReviewWebResponse {
                param([String]$Json, [System.Net.HttpStatusCode]$Status = 'OK')

                [PSCustomObject]@{
                    StatusCode       = $Status
                    Content          = $Json
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($Json))
                    Headers          = @{}
                }
            }
        }

        BeforeEach {
            $script:previousDefault = Get-JiraConnection -Default
        }

        AfterEach {
            Get-JiraConnection | Where-Object Name -Like 'review-*' | Disconnect-Jira
            if ($previousDefault -and $previousDefault.State -eq 'Active') {
                $previousDefault | Select-JiraConnection | Out-Null
            }
        }

        It 'preserves a transport failure from the HTTP boundary without registering a connection' {
            Mock Invoke-WebRequest { throw [System.Net.WebException]::new('Connection refused sentinel') }

            { Connect-Jira -Name review-transport -Uri https://jira.example.com -Anonymous } |
                Should -Throw -ExpectedMessage '*Connection refused sentinel*'

            Get-JiraConnection -Name review-transport -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
            Should -Invoke Invoke-WebRequest -Exactly 1
        }

        It 'points to ApiToken when a Cloud site rejects a credential, and keeps the original error' {
            Mock Invoke-WebRequest { New-ReviewWebResponse '{"errorMessages":["Unauthorized"]}' ([System.Net.HttpStatusCode]::Unauthorized) }
            $token = [SecureString]::new()
            $token.AppendChar('x')
            $credential = [PSCredential]::new('me@example.com', $token)

            { Connect-Jira -Name review-credential -Uri https://site.atlassian.net -Credential $credential -WarningVariable script:warnings -WarningAction SilentlyContinue } |
                Should -Throw -ErrorId 'InvalidResponse.Status401*'

            $script:warnings | Should -BeLike '*-EmailAddress with -ApiToken*'
            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Uri.Host -eq 'site.atlassian.net' }
        }

        It 'says how to replace a saved credential that Jira rejects' {
            Mock Invoke-WebRequest { New-ReviewWebResponse '{"errorMessages":["Unauthorized"]}' ([System.Net.HttpStatusCode]::Unauthorized) }
            $secret = [SecureString]::new()
            $secret.AppendChar('x')
            Mock Get-AtlassianSavedCredential { [PSCustomObject]@{ AuthenticationMode = 'PersonalAccessToken'; Username = ''; Secret = $secret } }

            { Connect-Jira -Name review-saved -Uri https://jira.example.com -WarningVariable script:warnings -WarningAction SilentlyContinue } |
                Should -Throw -ErrorId 'InvalidResponse.Status401*'

            $script:warnings | Should -BeLike "*saved credential of 'review-saved'*-SaveCredential*"
        }

        It 'uses site resource links through the Cloud gateway after metadata HTTP <Status>' -ForEach @(
            @{ Status = 200 }
            @{ Status = 403 }
            @{ Status = 404 }
            @{ Status = 405 }
        ) {
            $script:metadataStatus = [System.Net.HttpStatusCode]$Status
            Mock Invoke-WebRequest {
                switch ($Uri.AbsolutePath) {
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/serverInfo' {
                        if ($script:metadataStatus -eq [System.Net.HttpStatusCode]::OK) {
                            New-ReviewWebResponse '{"version":"11.0","deploymentType":"Cloud","baseUrl":"https://site.atlassian.net"}'
                        }
                        else { New-ReviewWebResponse '{}' $script:metadataStatus }
                    }
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/myself' {
                        New-ReviewWebResponse '{"accountId":"review-account","self":"https://site.atlassian.net/rest/api/2/user?accountId=review-account"}'
                    }
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/issue/TEST-1' {
                        New-ReviewWebResponse '{"id":"1","key":"TEST-1","self":"https://site.atlassian.net/rest/api/2/issue/1","fields":{"summary":"Test"}}'
                    }
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/issue/1/comment' {
                        New-ReviewWebResponse '{"startAt":0,"maxResults":50,"total":1,"comments":[{"id":"2","body":"Review comment"}]}'
                    }
                    default { throw "Unexpected request: $($Uri.AbsolutePath)" }
                }
            }

            $connection = Connect-Jira -Name review-gateway -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -EmailAddress identity@example.com -ApiToken test-token
            $comments = @(Get-JiraIssueComment -Issue TEST-1 -Connection $connection)

            $connection.SiteUri.AbsoluteUri | Should -Be 'https://site.atlassian.net/'
            $comments.Count | Should -Be 1
            $comments[0].Body | Should -Be 'Review comment'
            { Invoke-JiraMethod -Uri https://foreign.atlassian.net/rest/api/2/issue/1 -Connection $connection } |
                Should -Throw '*does not belong*'
            Should -Invoke Invoke-WebRequest -Exactly 4 -ParameterFilter {
                $Uri.Host -eq 'api.atlassian.com' -and
                $Uri.AbsolutePath.StartsWith('/ex/jira/11111111-1111-1111-1111-111111111111/')
            }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.Host -ne 'api.atlassian.com' }
        }

        It 'sends profile headers to Cloud site discovery but not to the gateway' {
            Mock Resolve-JiraEndpoint {
                @{
                    SiteUri = $Uri
                    BaseUri = [Uri]'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111'
                    CloudId = '11111111-1111-1111-1111-111111111111'
                }
            }
            Mock Invoke-WebRequest {
                switch ($Uri.AbsolutePath) {
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/serverInfo' {
                        New-ReviewWebResponse '{"version":"11.0","deploymentType":"Cloud","baseUrl":"https://site.atlassian.net"}'
                    }
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/myself' {
                        New-ReviewWebResponse '{"accountId":"review-account"}'
                    }
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/issue/TEST-1' {
                        New-ReviewWebResponse '{"id":"1","key":"TEST-1","self":"https://site.atlassian.net/rest/api/2/issue/1","fields":{"summary":"Test"}}'
                    }
                    default { throw "Unexpected request: $($Uri.AbsolutePath)" }
                }
            }
            Add-AtlassianServerConfiguration -Name review-routed -Type Jira -Uri https://site.atlassian.net -Headers @{ 'X-Route' = 'blue' }

            try {
                $connection = Get-AtlassianServerConfiguration -Name review-routed | Connect-Jira -EmailAddress identity@example.com -ApiToken test-token
                $null = Get-JiraIssue -Key TEST-1 -Connection $connection

                $connection.BaseUri.Host | Should -Be 'api.atlassian.com'
                Should -Invoke Resolve-JiraEndpoint -Exactly 1 -ParameterFilter {
                    $ApiToken -and $Uri.Host -eq 'site.atlassian.net' -and $Headers['X-Route'] -eq 'blue'
                }
                Should -Invoke Invoke-WebRequest -Exactly 3
                Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Headers.ContainsKey('X-Route') }
            }
            finally {
                Remove-AtlassianServerConfiguration -Name review-routed -Confirm:$false
            }
        }

        It 'records a custom domain from the gateway as the site and sends its links to the gateway: <Source>' -ForEach @(
            @{ Source = 'baseUrl'; Metadata = '{"deploymentType":"Cloud","baseUrl":"https://jira.acme.example"}'; Identity = '{"accountId":"review-account"}' }
            @{ Source = 'myself.self'; Metadata = '{"deploymentType":"Cloud"}'; Identity = '{"accountId":"review-account","self":"https://jira.acme.example/rest/api/2/user?accountId=review-account"}' }
        ) {
            $script:reviewMetadata = $Metadata
            $script:reviewIdentity = $Identity
            Mock Invoke-WebRequest {
                switch ($Uri.AbsolutePath) {
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/serverInfo' { New-ReviewWebResponse $script:reviewMetadata }
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/myself' { New-ReviewWebResponse $script:reviewIdentity }
                    '/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/issue/1' { New-ReviewWebResponse '{"id":"1","key":"TEST-1"}' }
                    default { throw "Unexpected request: $($Uri.AbsoluteUri)" }
                }
            }

            $connection = Connect-Jira -Name review-custom-domain -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -EmailAddress identity@example.com -ApiToken test-token
            $issue = Invoke-JiraMethod -Uri https://jira.acme.example/rest/api/2/issue/1 -Connection $connection

            $connection.SiteUri.AbsoluteUri | Should -Be 'https://jira.acme.example/'
            $issue.key | Should -Be 'TEST-1'
            Should -Invoke Invoke-WebRequest -Exactly 3 -ParameterFilter { $Uri.Host -eq 'api.atlassian.com' }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.Host -ne 'api.atlassian.com' }
        }

        It 'ignores a myself.self that names no site: <Self>' -ForEach @(
            @{ Self = 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/user?accountId=review-account' }
            @{ Self = 'https://jira.acme.example/secure/ViewProfile.jspa' }
            @{ Self = 'not a URL' }
        ) {
            $script:identitySelf = $Self
            Mock Invoke-WebRequest {
                if ($Uri.AbsolutePath.EndsWith('/serverInfo')) {
                    New-ReviewWebResponse '{}' ([System.Net.HttpStatusCode]::NotFound)
                }
                else {
                    New-ReviewWebResponse (@{ accountId = 'review-account'; self = $script:identitySelf } | ConvertTo-Json -Compress)
                }
            }

            $connection = Connect-Jira -Name review-no-site -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -EmailAddress identity@example.com -ApiToken test-token

            $connection.SiteUri | Should -BeNullOrEmpty
            $connection.DeploymentType | Should -Be 'Cloud'
        }

        It 'rejects invalid site information in authenticated myself.self: <Self>' -ForEach @(
            @{ Self = 'http://site.atlassian.net/rest/api/2/user' }
            @{ Self = 'https://user:secret@site.atlassian.net/rest/api/2/user' }
            @{ Self = 'https://api.atlassian.com/ex/jira/22222222-2222-2222-2222-222222222222/rest/api/2/user' }
            @{ Self = 'https://api.atlassian.com/rest/api/2/user' }
        ) {
            $script:identitySelf = $Self
            Mock Invoke-WebRequest {
                if ($Uri.AbsolutePath.EndsWith('/serverInfo')) {
                    New-ReviewWebResponse '{}' ([System.Net.HttpStatusCode]::NotFound)
                }
                else {
                    New-ReviewWebResponse (@{ accountId = 'review-account'; self = $script:identitySelf } | ConvertTo-Json -Compress)
                }
            }

            { Connect-Jira -Name review-invalid-self -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -EmailAddress identity@example.com -ApiToken test-token } |
                Should -Throw
            Get-JiraConnection -Name review-invalid-self -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            Should -Invoke Invoke-WebRequest -Exactly 2
        }

        It 'rejects an invalid site origin in explicit gateway metadata: <BaseUrl>' -ForEach @(
            @{ BaseUrl = 'http://site.atlassian.net' }
            @{ BaseUrl = 'https://api.atlassian.com' }
            @{ BaseUrl = 'https://site.atlassian.net/path' }
            @{ BaseUrl = 'https://site.atlassian.net?token=value' }
        ) {
            Mock Invoke-WebRequest {
                New-ReviewWebResponse (@{
                        version        = '11.0'
                        deploymentType = 'Cloud'
                        baseUrl        = $BaseUrl
                    } | ConvertTo-Json -Compress)
            }

            { Connect-Jira -Name review-invalid -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -Anonymous } |
                Should -Throw -ExpectedMessage '*baseUrl*'

            Get-JiraConnection -Name review-invalid -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
            Should -Invoke Invoke-WebRequest -Exactly 1
        }
    }
}

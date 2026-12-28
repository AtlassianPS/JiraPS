#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Jira deployment validation' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
            $script:moduleToTest = Initialize-TestEnvironment

            function Get-ValidationWebResponse {
                param([String]$Json, [System.Net.HttpStatusCode]$Status = 'OK')

                [PSCustomObject]@{
                    StatusCode       = $Status
                    Content          = $Json
                    RawContentStream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($Json))
                    Headers          = @{ 'Content-Type' = 'application/json' }
                    # The mocks that call this function supply the requested $Uri.
                    BaseResponse     = @{ ResponseUri = $Uri }
                }
            }
        }

        BeforeEach {
            $script:previousDefault = Get-JiraConnection -Default
            $script:metadata = '{"deploymentType":"Server"}'
            $script:metadataStatus = [System.Net.HttpStatusCode]::OK
            $script:identity = '{"name":"validated-user"}'
            $script:identityStatus = [System.Net.HttpStatusCode]::OK
            $script:projects = '[{"id":"10000","key":"PUBLIC","name":"Public project","self":"https://jira.example.com/rest/api/2/project/10000"}]'
            Mock Invoke-WebRequest {
                switch -Regex ($Uri.AbsolutePath) {
                    '/_edge/tenant_info$' {
                        Get-ValidationWebResponse '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
                    }
                    '/rest/api/2/serverInfo$' { Get-ValidationWebResponse $script:metadata $script:metadataStatus }
                    '/rest/api/2/myself$' { Get-ValidationWebResponse $script:identity $script:identityStatus }
                    '/rest/api/2/project$' { Get-ValidationWebResponse $script:projects }
                    default { throw 'Unexpected validation request.' }
                }
            }
        }

        AfterEach {
            Get-JiraConnection | Where-Object Name -Like 'validation-*' | Disconnect-Jira
            if ($previousDefault -and $previousDefault.State -eq 'Active') {
                $previousDefault | Select-JiraConnection | Out-Null
            }
        }

        It 'accepts recognized <Deployment> metadata without a version' -ForEach @(
            @{ Deployment = 'Cloud'; Identity = '{"accountId":"validated-user"}' }
            @{ Deployment = 'Server'; Identity = '{"name":"validated-user"}' }
            @{ Deployment = 'Data Center'; Identity = '{"name":"validated-user"}' }
        ) {
            $script:metadata = @{ deploymentType = $Deployment } | ConvertTo-Json -Compress
            $script:identity = $Identity
            $connection = Connect-Jira -Name validation-version -Uri https://jira.example.com -PersonalAccessToken sentinel-token
            $connection.DeploymentType | Should -Be $Deployment
            $connection.Username | Should -Be 'validated-user'
            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/myself' }
        }

        It 'uses Cloud gateway and identity evidence after metadata HTTP <Status>' -ForEach @(
            @{ Status = 403 }
            @{ Status = 404 }
            @{ Status = 405 }
        ) {
            $script:metadataStatus = [System.Net.HttpStatusCode]$Status
            $script:identity = '{"accountId":"validated-account"}'
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -ParameterFilter { $Uri.AbsolutePath -eq '/_edge/tenant_info' } {
                Get-ValidationWebResponse '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
            }
            $connection = Connect-Jira -Name validation-cloud -Uri https://site.atlassian.net -EmailAddress user@example.com -ApiToken sentinel-token
            $connection.DeploymentType | Should -Be 'Cloud'
            $connection.Username | Should -Be 'validated-account'
            $connection.CloudId | Should -Be '11111111-1111-1111-1111-111111111111'
            Should -Invoke 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -Exactly 1 -ParameterFilter {
                $Uri.AbsolutePath -eq '/_edge/tenant_info' -and -not $Headers.Authorization -and -not $Credential
            }
            Should -Invoke Invoke-WebRequest -Exactly 2 -ParameterFilter {
                $Uri.Host -eq 'api.atlassian.com' -and $Headers.Authorization -eq 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('user@example.com:sentinel-token'))
            }
        }

        It 'sends the API token only to the gateway when discovery is redirected' {
            $script:metadata = '{"deploymentType":"Cloud"}'
            $script:identity = '{"accountId":"validated-account"}'
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -ParameterFilter { $Uri.AbsolutePath -eq '/_edge/tenant_info' } {
                $response = Get-ValidationWebResponse '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
                $response.BaseResponse = @{ ResponseUri = [Uri]'https://home.acme.example/_edge/tenant_info' }
                $response
            }

            $connection = Connect-Jira -Name validation-redirect -Uri https://jira.acme.example -EmailAddress user@example.com -ApiToken sentinel-token
            $null = Invoke-JiraMethod -Uri https://home.acme.example/rest/api/2/project -Connection $connection

            $connection.Uri.Host | Should -Be 'jira.acme.example'
            $connection.SiteUri.AbsoluteUri | Should -Be 'https://home.acme.example/'
            { Invoke-JiraMethod -Uri https://foreign.example.com/rest/api/2/project -Connection $connection } | Should -Throw '*does not belong*'
            Should -Invoke 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -Exactly 1 -ParameterFilter {
                $Uri.Host -eq 'jira.acme.example' -and
                -not $Headers.Authorization -and
                -not $Credential -and
                -not $WebSession
            }
            Should -Invoke Invoke-WebRequest -Exactly 3 -ParameterFilter {
                $Uri.Host -eq 'api.atlassian.com' -and
                $Headers.Authorization -and
                $MaximumRedirection -eq 0
            }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.Host -ne 'api.atlassian.com' -and $Headers.Authorization }
        }

        It 'trusts the address that answered a redirect but not the redirecting one when Jira reports <Reported>' -ForEach @(
            @{ Reported = 'a third address'; BaseUrl = 'https://acme.atlassian.net'; SiteUri = 'https://acme.atlassian.net/'; Trusted = 'https://home.acme.example', 'https://acme.atlassian.net'; Foreign = @('https://jira.acme.example') }
            @{ Reported = 'no address'; BaseUrl = $null; SiteUri = 'https://home.acme.example/'; Trusted = @('https://home.acme.example'); Foreign = 'https://jira.acme.example', 'https://acme.atlassian.net' }
        ) {
            $script:metadata = @{ deploymentType = 'Cloud'; baseUrl = $BaseUrl } | ConvertTo-Json -Compress
            $script:identity = '{"accountId":"validated-account"}'
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -ParameterFilter { "$Uri" -eq 'https://jira.acme.example/_edge/tenant_info' } {
                $response = Get-ValidationWebResponse '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
                $response.BaseResponse = @{ ResponseUri = [Uri]'https://home.acme.example/_edge/tenant_info' }
                $response
            }
            $savedServer = [PSCustomObject]@{ Name = 'validation-redirect'; Type = 'Jira'; Uri = 'https://jira.acme.example' }
            $opened = $savedServer | Connect-Jira -EmailAddress user@example.com -ApiToken sentinel-token

            # Commands get the connection from the registry, so it must keep the discovered address there and through the pipeline.
            $listed = Get-JiraConnection | Where-Object Name -EQ 'validation-redirect'
            $selected = Get-JiraConnection -Name validation-redirect | Select-JiraConnection
            $listed.Uri.AbsoluteUri | Should -Be 'https://jira.acme.example/'
            $listed.SiteUri.AbsoluteUri | Should -Be $SiteUri
            foreach ($connection in $opened, $listed, $selected, (Get-JiraConnection -Default)) {
                foreach ($link in $Trusted) {
                    (Resolve-JiraResourceUri -Uri "$link/rest/api/2/project" -RequestContext $connection).AbsoluteUri |
                        Should -Be 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/project'
                    $objects = [AtlassianPS.JiraPS.Field]@{ Id = 'summary'; SourceUri = $link }, [AtlassianPS.JiraPS.Version]@{ Id = '1'; RestUrl = "$link/rest/api/2/version/1" }
                    foreach ($object in $objects) { { Confirm-JiraObjectOrigin -InputObject $object -RequestContext $connection } | Should -Not -Throw }
                }
                foreach ($link in $Foreign) {
                    $objects = [AtlassianPS.JiraPS.Field]@{ Id = 'summary'; SourceUri = $link }, [AtlassianPS.JiraPS.Version]@{ Id = '1'; RestUrl = "$link/rest/api/2/version/1" }
                    foreach ($object in $objects) { { Confirm-JiraObjectOrigin -InputObject $object -RequestContext $connection } | Should -Throw -ErrorId 'JiraObjectOrigin.OtherConnection' }
                }
            }
            Should -Invoke Invoke-WebRequest -Exactly 3

            foreach ($link in $Foreign) {
                { Invoke-JiraMethod -Uri "$link/rest/api/2/project" } | Should -Throw '*does not belong*'
                { Invoke-JiraMethod -Uri "$link/rest/api/2/project" -Connection validation-redirect } | Should -Throw '*does not belong*'
            }
            Should -Invoke Invoke-WebRequest -Exactly 3
            foreach ($link in $Trusted) { $null = Invoke-JiraMethod -Uri "$link/rest/api/2/project" -Connection validation-redirect }
            Should -Invoke Invoke-WebRequest -Exactly (2 + $Trusted.Count) -ParameterFilter { $Uri.Host -eq 'api.atlassian.com' -and $Headers.Authorization }
            Should -Invoke Invoke-WebRequest -Exactly (3 + $Trusted.Count)

            # The configured address still identifies the connection, so the same user can renew it.
            $renewed = $savedServer | Connect-Jira -EmailAddress user@example.com -ApiToken renewed-token
            $opened.State | Should -Be 'Disconnected'
            (Get-JiraConnection -Name validation-redirect).InstanceId | Should -Be $renewed.InstanceId
        }

        It 'uses explicit gateway resources without site metadata: <Self>' -ForEach @(
            @{ Self = $null }
            @{ Self = 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111/rest/api/2/user?accountId=validated-account' }
        ) {
            $script:metadataStatus = [System.Net.HttpStatusCode]::NotFound
            $script:identity = @{ accountId = 'validated-account'; self = $Self } | ConvertTo-Json -Compress
            $connection = Connect-Jira -Name validation-gateway -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -EmailAddress user@example.com -ApiToken sentinel-token

            $projects = @(Invoke-JiraMethod -Uri '/rest/api/2/project' -Connection $connection)

            $connection.SiteUri | Should -BeNullOrEmpty
            $connection.DeploymentType | Should -Be 'Cloud'
            $projects[0].key | Should -Be 'PUBLIC'
            Should -Invoke Invoke-WebRequest -Exactly 3 -ParameterFilter {
                $Uri.Host -eq 'api.atlassian.com' -and
                $Uri.AbsolutePath.StartsWith('/ex/jira/11111111-1111-1111-1111-111111111111/')
            }
        }

        It 'infers Server from a validated username after metadata HTTP <Status>' -ForEach @(
            @{ Status = 200 }
            @{ Status = 403 }
            @{ Status = 404 }
            @{ Status = 405 }
        ) {
            $script:metadata = '{}'
            $script:metadataStatus = [System.Net.HttpStatusCode]$Status
            $connection = Connect-Jira -Name validation-server -Uri https://jira.example.com -PersonalAccessToken sentinel-token
            $connection.DeploymentType | Should -Be 'Server'
            $connection.Username | Should -Be 'validated-user'
            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/myself' }
        }

        It 'infers Cloud from accountId without a gateway when metadata is restricted' {
            $script:metadataStatus = [System.Net.HttpStatusCode]::Forbidden
            $script:identity = '{"accountId":"validated-account"}'
            $password = [SecureString]::new()
            foreach ($character in 'sentinel-token'.ToCharArray()) { $password.AppendChar($character) }
            $credential = [PSCredential]::new('user@example.com', $password)
            $connection = Connect-Jira -Name validation-cloud-credential -Uri https://site.atlassian.net -Credential $credential
            $connection.DeploymentType | Should -Be 'Cloud'
            $connection.CloudId | Should -BeNullOrEmpty
        }

        It 'rejects identity denial with HTTP <Status> despite recognized metadata' -ForEach @(
            @{ Status = 401 }
            @{ Status = 403 }
        ) {
            $script:identityStatus = [System.Net.HttpStatusCode]$Status
            { Connect-Jira -Name validation-denied -Uri https://jira.example.com -PersonalAccessToken sentinel-token -Default } |
                Should -Throw -ErrorId "InvalidResponse.Status$Status*"
            Get-JiraConnection -Name validation-denied -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
        }

        It 'rejects ambiguous or invalid identities: <Identity>' -ForEach @(
            @{ Identity = '{"accountId":"account","name":"user"}' }
            @{ Identity = '{}' }
            @{ Identity = '{"name":" "}' }
            @{ Identity = '{"accountId":123}' }
        ) {
            $script:metadata = '{}'
            $script:identity = $Identity
            { Connect-Jira -Name validation-invalid -Uri https://jira.example.com -PersonalAccessToken sentinel-token -Default } | Should -Throw '*identity*'
            Get-JiraConnection -Name validation-invalid -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
        }

        It 'rejects contradictory metadata and identity' -ForEach @(
            @{ Metadata = 'Cloud'; Identity = '{"name":"user"}' }
            @{ Metadata = 'Server'; Identity = '{"accountId":"account"}' }
            @{ Metadata = 'Data Center'; Identity = '{"accountId":"account"}' }
        ) {
            $script:metadata = @{ deploymentType = $Metadata } | ConvertTo-Json -Compress
            $script:identity = $Identity
            { Connect-Jira -Name validation-conflict -Uri https://jira.example.com -PersonalAccessToken sentinel-token -Default } | Should -Throw '*Conflicting*'
            Get-JiraConnection -Name validation-conflict -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-JiraConnection -Default).InstanceId | Should -Be $previousDefault.InstanceId
        }

        It 'rejects identity evidence that contradicts the resolved Cloud gateway' {
            $script:metadataStatus = [System.Net.HttpStatusCode]::NotFound
            { Connect-Jira -Name validation-conflict -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -EmailAddress user@example.com -ApiToken sentinel-token } | Should -Throw '*Conflicting*'
        }

        It 'preserves metadata HTTP <Status> instead of falling back' -ForEach @(
            @{ Status = 401 }
            @{ Status = 500 }
        ) {
            $script:metadataStatus = [System.Net.HttpStatusCode]$Status
            { Connect-Jira -Name validation-http -Uri https://jira.example.com -PersonalAccessToken sentinel-token } | Should -Throw -ErrorId "InvalidResponse.Status$Status*"
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/myself' }
        }

        It 'rejects an unrecognized deployment in a metadata response' {
            $script:metadata = '{"deploymentType":"Other"}'
            { Connect-Jira -Name validation-product -Uri https://jira.example.com -Anonymous } | Should -Throw '*recognizable Jira server information*'
        }

        It 'rejects malformed metadata without attempting a fallback: <Metadata>' -ForEach @(
            @{ Metadata = '"signed out"' }
            @{ Metadata = '42' }
            @{ Metadata = 'null' }
            @{ Metadata = '[]' }
            @{ Metadata = '{"baseUrl":["https://jira.example.com"]}' }
            @{ Metadata = '{"deploymentType":false}' }
            @{ Metadata = '{"deploymentType":0}' }
            @{ Metadata = '{"deploymentType":["Server"]}' }
        ) {
            $script:metadata = $Metadata
            { Connect-Jira -Name validation-product -Uri https://jira.example.com -Anonymous } | Should -Throw '*recognizable Jira server information*'
            Should -Invoke Invoke-WebRequest -Exactly 1
        }

        It 'treats an anonymous gateway connection without deployment metadata as Cloud' {
            $script:metadataStatus = [System.Net.HttpStatusCode]::NotFound
            $connection = Connect-Jira -Name validation-anonymous -Uri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -Anonymous
            $connection.DeploymentType | Should -Be 'Cloud'
            Should -Invoke Invoke-WebRequest -Exactly 1
        }

        It 'validates anonymous connections through recognized <Deployment> metadata' -ForEach @(
            @{ Deployment = 'Cloud' }
            @{ Deployment = 'Server' }
            @{ Deployment = 'Data Center' }
        ) {
            $script:metadata = @{ deploymentType = $Deployment } | ConvertTo-Json -Compress
            $connection = Connect-Jira -Name validation-anonymous -Uri https://jira.example.com -Anonymous
            $connection.DeploymentType | Should -Be $Deployment
            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/serverInfo' }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/project' }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Uri.AbsolutePath -eq '/rest/api/2/myself' }
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Headers.Authorization -or $Headers.Cookie -or $Credential }
        }

        It 'treats anonymous connections without deployment metadata as Server after HTTP <Status>: <Metadata>' -ForEach @(
            @{ Status = 200; Metadata = '{}' }
            @{ Status = 200; Metadata = '{"deploymentType":" "}' }
            @{ Status = 403; Metadata = '{}' }
            @{ Status = 404; Metadata = '{}' }
            @{ Status = 405; Metadata = '{}' }
        ) {
            $script:metadataStatus = [System.Net.HttpStatusCode]$Status
            $script:metadata = $Metadata
            $connection = Connect-Jira -Name validation-anonymous -Uri https://jira.example.com -Anonymous
            $connection.DeploymentType | Should -Be 'Server'
            $connection.Username | Should -BeNullOrEmpty
            Should -Invoke Invoke-WebRequest -Exactly 1
            Should -Invoke Invoke-WebRequest -Exactly 0 -ParameterFilter { $Headers.Authorization -or $Headers.Cookie -or $Credential }
        }

        It 'reports where the deployment came from in verbose output' {
            $script:metadata = '{}'
            $messages = Connect-Jira -Name validation-verbose -Uri https://jira.example.com -Anonymous -Verbose 4>&1 |
                Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }
            $messages.Message -join [Environment]::NewLine | Should -BeLike '*Jira deployment Server from missing deployment information.*'
        }

        It 'reaches a Cloud custom domain through <Endpoint>: <Mode>' -ForEach @(
            @{ Mode = 'Anonymous'; Endpoint = 'https://acme.atlassian.net'; Authentication = @{ Anonymous = $true }; CredentialRequests = 0; SiteUri = 'https://jira.acme.example/' }
            @{ Mode = 'Credential'; Endpoint = 'https://acme.atlassian.net'; Authentication = @{ Credential = [PSCredential]::new('user@example.com', [Net.NetworkCredential]::new('', 'sentinel-token').SecurePassword) }; CredentialRequests = 1; SiteUri = 'https://jira.acme.example/' }
            @{ Mode = 'ApiToken'; Endpoint = 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111'; Authentication = @{ EmailAddress = 'user@example.com'; ApiToken = 'sentinel-token' }; CredentialRequests = 0; SiteUri = 'https://acme.atlassian.net/' }
        ) {
            $script:metadata = '{"deploymentType":"Cloud","baseUrl":"https://acme.atlassian.net","displayUrl":"https://jira.acme.example"}'
            $script:identity = @{ accountId = 'validated-account'; self = "$Endpoint/rest/api/2/user?accountId=validated-account" } | ConvertTo-Json -Compress
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -ParameterFilter { "$Uri" -eq 'https://jira.acme.example/_edge/tenant_info' } {
                Get-ValidationWebResponse '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
            }

            $connection = Connect-Jira -Uri https://jira.acme.example @Authentication
            try {
                $connection.Name | Should -Be 'jira.acme.example'
                $connection.BaseUri.AbsoluteUri.TrimEnd('/') | Should -Be $Endpoint
                $connection.Uri.AbsoluteUri | Should -Be 'https://jira.acme.example/'
                $connection.SiteUri.AbsoluteUri | Should -Be $SiteUri
                # A credential reaches the custom domain only with the metadata request, an API token never.
                Should -Invoke Invoke-WebRequest -Exactly $CredentialRequests -ParameterFilter { $Uri.Host -eq 'jira.acme.example' -and $Headers.Authorization }
                foreach ($link in 'https://jira.acme.example', 'https://acme.atlassian.net', $Endpoint) {
                    (Resolve-JiraResourceUri -Uri "$link/rest/api/2/issue/1" -RequestContext $connection).AbsoluteUri |
                        Should -Be "$Endpoint/rest/api/2/issue/1"
                    $field = [AtlassianPS.JiraPS.Field]@{ Id = 'summary'; SourceUri = $link }
                    { Confirm-JiraObjectOrigin -InputObject $field -RequestContext $connection } | Should -Not -Throw
                }
                foreach ($link in 'https://other.atlassian.net', 'https://other.acme.example', 'https://api.atlassian.com/ex/jira/22222222-2222-2222-2222-222222222222') {
                    { Resolve-JiraResourceUri -Uri "$link/rest/api/2/issue/1" -RequestContext $connection } | Should -Throw '*does not belong*'
                }
            }
            finally { $connection | Disconnect-Jira }
        }

        It 'sends saved headers to the custom domain only for discovery, not to the address Jira reports' {
            $script:metadata = '{"deploymentType":"Cloud","baseUrl":"https://acme.atlassian.net","displayUrl":"https://jira.acme.example"}'
            $script:identity = '{"accountId":"validated-account"}'
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -ParameterFilter { "$Uri" -eq 'https://jira.acme.example/_edge/tenant_info' } {
                Get-ValidationWebResponse '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
            }
            $savedServer = [PSCustomObject]@{ Name = 'validation-headers'; Type = 'Jira'; Uri = 'https://jira.acme.example'; Headers = @{ 'X-Route' = 'blue' } }

            $connection = $savedServer | Connect-Jira -EmailAddress user@example.com -ApiToken sentinel-token
            foreach ($link in 'https://jira.acme.example', 'https://acme.atlassian.net') {
                $null = Invoke-JiraMethod -Uri "$link/rest/api/2/project" -Connection $connection
            }

            Should -Invoke Invoke-WebRequest -Exactly 1 -ParameterFilter { "$Uri" -eq 'https://jira.acme.example/_edge/tenant_info' -and $Headers['X-Route'] -eq 'blue' -and -not $Headers.Authorization }
            Should -Invoke Invoke-WebRequest -Exactly 4 -ParameterFilter { $Uri.Host -eq 'api.atlassian.com' -and -not $Headers.ContainsKey('X-Route') }
            Should -Invoke Invoke-WebRequest -Exactly 5
        }

        It 'keeps the discovered site when the gateway reports no usable address: <BaseUrl>' -ForEach @(
            @{ BaseUrl = $null }
            @{ BaseUrl = 'https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111' }
            @{ BaseUrl = 'http://acme.atlassian.net' }
        ) {
            $script:metadata = @{ deploymentType = 'Cloud'; baseUrl = $BaseUrl } | ConvertTo-Json -Compress
            $script:identity = '{"accountId":"validated-account"}'
            Mock 'Microsoft.PowerShell.Utility\Invoke-WebRequest' -ParameterFilter { "$Uri" -eq 'https://jira.acme.example/_edge/tenant_info' } {
                Get-ValidationWebResponse '{"cloudId":"11111111-1111-1111-1111-111111111111"}'
            }

            $connection = Connect-Jira -Name validation-discovered -Uri https://jira.acme.example -EmailAddress user@example.com -ApiToken sentinel-token

            $connection.SiteUri.AbsoluteUri | Should -Be 'https://jira.acme.example/'
        }

        It 'lets Jira validate a Cloud endpoint whose metadata names no other site: <BaseUrl>' -ForEach @(
            @{ BaseUrl = $null }
            @{ BaseUrl = 'https://jira.acme.example' }
        ) {
            $script:metadata = @{ deploymentType = 'Cloud'; baseUrl = $BaseUrl } | ConvertTo-Json -Compress
            $script:identity = '{"accountId":"validated-account"}'
            $connection = Connect-Jira -Name validation-alias -Uri https://jira.acme.example -PersonalAccessToken sentinel-token
            $connection.DeploymentType | Should -Be 'Cloud'
            $connection.SiteUri.Host | Should -Be 'jira.acme.example'
        }

        It 'keeps a direct atlassian.net connection whose metadata names another site' {
            $script:metadata = '{"deploymentType":"Cloud","baseUrl":"https://renamed.atlassian.net"}'
            $script:identity = '{"accountId":"validated-account"}'
            $password = [SecureString]::new()
            foreach ($character in 'sentinel-token'.ToCharArray()) { $password.AppendChar($character) }
            $connection = Connect-Jira -Name validation-site -Uri https://site.atlassian.net -Credential ([PSCredential]::new('user@example.com', $password))
            $connection.DeploymentType | Should -Be 'Cloud'
            $connection.BaseUri.Host | Should -Be 'site.atlassian.net'
        }

        It 'does not broaden the creation probe allowlist: <Mode> <Method> <Resource>' -ForEach @(
            @{ Mode = 'Anonymous'; Method = 'GET'; Resource = '/rest/api/2/project' }
            @{ Mode = 'Anonymous'; Method = 'POST'; Resource = '/rest/api/2/project' }
            @{ Mode = 'PersonalAccessToken'; Method = 'GET'; Resource = '/rest/api/2/project' }
            @{ Mode = 'Anonymous'; Method = 'GET'; Resource = '/rest/api/2/issue/TEST-1' }
        ) {
            $authentication = if ($Mode -eq 'Anonymous') { @{} }
            else { @{ PersonalAccessToken = 'sentinel-token' } }
            $candidate = New-TestJiraConnection -Name validation-probe -Candidate @authentication
            try {
                { Invoke-JiraRequest -Uri $Resource -Method $Method -RequestContext $candidate } | Should -Throw '*restricted*'
                Should -Invoke Invoke-WebRequest -Exactly 0
            }
            finally { $candidate.Dispose() }
        }

        It '<CommandName> rejects a deployment argument before making requests' -ForEach @(
            @{ CommandName = 'Connect-Jira' }
        ) {
            { & $CommandName -Name validation-binding -Uri https://jira.example.com -Anonymous -DeploymentType Server } | Should -Throw -ErrorId 'NamedParameterNotFound,*'
            Should -Invoke Invoke-WebRequest -Exactly 0
        }
    }
}

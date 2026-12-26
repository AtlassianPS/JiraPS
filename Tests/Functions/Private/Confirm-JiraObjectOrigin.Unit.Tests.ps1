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

    Describe 'Confirm-JiraObjectOrigin' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:server = New-TestJiraConnection -Name origin-server -Candidate -BaseUri https://jira.example.com/jira
            $script:gateway = New-TestJiraConnection -Name origin-gateway -Candidate -BaseUri https://api.atlassian.com/ex/jira/11111111-1111-1111-1111-111111111111 -SiteUri https://site.atlassian.net -CloudId 11111111-1111-1111-1111-111111111111
        }
        AfterAll {
            $server.Dispose()
            $gateway.Dispose()
        }

        It 'accepts <Name>' -ForEach @(
            @{ Name = 'a bare identifier'; InputObject = [AtlassianPS.JiraPS.Version]@{ Id = '10001' }; Connection = 'server' }
            @{ Name = 'an object from the connection'; InputObject = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = 'https://jira.example.com/jira/rest/api/2/version/10001' }; Connection = 'server' }
            @{ Name = 'a field recorded with the site'; InputObject = [AtlassianPS.JiraPS.Field]@{ Id = 'customfield_10010'; SourceUri = 'https://jira.example.com/jira' }; Connection = 'server' }
            @{ Name = 'a Cloud object through the gateway'; InputObject = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = 'https://site.atlassian.net/rest/api/2/version/10001' }; Connection = 'gateway' }
        ) {
            { Confirm-JiraObjectOrigin -InputObject $InputObject -RequestContext (Get-Variable $Connection -ValueOnly) } | Should -Not -Throw
        }

        It 'rejects <Name>' -ForEach @(
            @{ Name = 'an object from another host'; Uri = 'https://other.example.com/rest/api/2/version/10001'; Origin = 'https://other.example.com/rest/api/2/version/10001' }
            @{ Name = 'an object from another installation on the host'; Uri = 'https://jira.example.com/rest/api/2/version/10001'; Origin = 'https://jira.example.com/rest/api/2/version/10001' }
        ) {
            $version = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = $Uri }

            $thrown = { Confirm-JiraObjectOrigin -InputObject $version -RequestContext $server } |
                Should -Throw -ErrorId 'JiraObjectOrigin.OtherConnection' -ExceptionType ([ArgumentException]) -PassThru
            $thrown.CategoryInfo.Category | Should -Be 'InvalidArgument'
            [Object]::ReferenceEquals($thrown.TargetObject, $version) | Should -BeTrue
            $thrown.Exception.Message | Should -BeLike "The AtlassianPS.JiraPS.Version was read from '$Origin', which does not belong to the selected connection endpoint 'origin-server' (https://jira.example.com/jira*). Read it again with -Connection 'origin-server', or pass its key or ID instead."
        }

        It 'tells installations on one host apart when Jira at <Endpoint> names its site <Site>' -ForEach @(
            @{ Endpoint = 'https://jira.example'; Site = 'https://jira.example/tracker' }
            @{ Endpoint = 'https://jira.example/tracker'; Site = 'https://jira.example' }
        ) {
            $connection = New-TestJiraConnection -Name origin-overlap -Candidate -BaseUri $Endpoint -SiteUri $Site
            try {
                foreach ($address in $Endpoint, $Site) {
                    $own = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = "$address/rest/api/2/version/10001" }
                    { Confirm-JiraObjectOrigin -InputObject $own -RequestContext $connection } | Should -Not -Throw
                }
                foreach ($address in 'https://jira.example/other', 'https://jira.example/tracker-old', 'https://jira.example/tracker/other', 'https://other.example/tracker') {
                    $foreign = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = "$address/rest/api/2/version/10001" }
                    { Confirm-JiraObjectOrigin -InputObject $foreign -RequestContext $connection } | Should -Throw -ErrorId 'JiraObjectOrigin.OtherConnection'
                }
            }
            finally { $connection.Dispose() }
        }

        It 'leaves user information and query out of the message' {
            $version = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = 'https://user:secret@other.example.com/rest/api/2/version/10001?token=secret' }

            $thrown = { Confirm-JiraObjectOrigin -InputObject $version -RequestContext $server } | Should -Throw -PassThru
            $thrown.Exception.Message | Should -Not -BeLike '*secret*'
        }

        It 'repeats nothing of an origin that is not an HTTP address: <Uri>' -ForEach @(
            @{ Uri = '//user:secret@other.example.com/rest/api/2/version/10001' }
            @{ Uri = 'user:secret@other.example.com/rest/api/2/version/10001' }
            @{ Uri = 'ftp://other.example.com/secret' }
        ) {
            $version = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = $Uri }

            $thrown = { Confirm-JiraObjectOrigin -InputObject $version -RequestContext $server } | Should -Throw -PassThru
            $thrown.Exception.Message | Should -BeLike 'The AtlassianPS.JiraPS.Version was read from an invalid address, which does not belong *'
            $thrown.Exception.Message | Should -Not -BeLike '*secret*'
        }

        It 'throws a script-terminating error' {
            $version = [AtlassianPS.JiraPS.Version]@{ Id = '10001'; RestUrl = 'https://other.example.com/rest/api/2/version/10001' }

            $thrown = { Confirm-JiraObjectOrigin -InputObject $version -RequestContext $server } | Should -Throw -PassThru
            # ThrowTerminatingError appends ',Confirm-JiraObjectOrigin' and stops only the caller's statement, so the caller would still send its request.
            # A test cannot observe that directly: Pester runs it inside try, where both forms stop the caller.
            $thrown.FullyQualifiedErrorId | Should -BeExactly 'JiraObjectOrigin.OtherConnection'
        }
    }
}

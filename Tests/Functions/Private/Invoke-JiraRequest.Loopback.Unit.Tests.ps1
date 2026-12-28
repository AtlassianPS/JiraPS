#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"
    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    # Mocks cannot show what Invoke-WebRequest keeps in its session or writes to the debug stream, so these tests use a local server.
    Describe 'Jira requests over HTTP' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
            $probe.Start()
            $script:baseUri = "http://localhost:$($probe.LocalEndpoint.Port)"
            $probe.Stop()

            $script:listener = [Net.HttpListener]::new()
            $listener.Prefixes.Add("$baseUri/")
            $listener.Start()
            $script:requests = [Collections.ArrayList]::Synchronized([Collections.ArrayList]::new())

            $script:server = [PowerShell]::Create()
            $null = $server.AddScript({
                    param($Listener, $Requests)
                    while ($Listener.IsListening) {
                        try { $context = $Listener.GetContext() }
                        catch { return }
                        $headers = @{}
                        foreach ($name in $context.Request.Headers.AllKeys) { $headers[$name] = $context.Request.Headers[$name] }
                        $null = $Requests.Add([PSCustomObject]@{ Path = $context.Request.Url.AbsolutePath; Headers = $headers })

                        $found = $context.Request.Url.AbsolutePath -notmatch 'missing|user/list'
                        $path = $context.Request.Url.AbsolutePath
                        $busy = $path -match 'busy' -and @($Requests | Where-Object Path -EQ $path).Count -eq 1
                        $json = if ($found) { '{"value":"sentinel-response"}' } else { '{"errorMessages":["Not here"]}' }
                        $bytes = [Text.Encoding]::UTF8.GetBytes($json)
                        $context.Response.StatusCode = if ($busy) { 503 } elseif ($found) { 200 } else { 404 }
                        if ($path -match '^/moved') { $context.Response.Redirect('/_edge/tenant_info') }
                        if ($path -eq '/chained') { $context.Response.Redirect('/moved') }
                        $context.Response.ContentType = 'application/json'
                        $context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
                        $context.Response.Close()
                    }
                }).AddArgument($listener).AddArgument($requests)
            $null = $server.BeginInvoke()
        }

        BeforeEach {
            $requests.Clear()
            $script:connection = New-TestJiraConnection -Name loopback -BaseUri $baseUri -PersonalAccessToken sentinel-token
        }

        AfterEach { $connection.Dispose() }

        AfterAll {
            $listener.Close()
            $server.Dispose()
        }

        It 'follows a discovery redirect and returns the address that answered' {
            $result = Invoke-JiraRequest -Uri "$baseUri/moved" -Discovery

            $result.value | Should -Be 'sentinel-response'
            $result.ResponseUri | Should -Be "$baseUri/_edge/tenant_info"
            $requests.Path | Should -Be @('/moved', '/_edge/tenant_info')
        }

        It 'does not follow a second discovery redirect' {
            { Invoke-JiraRequest -Uri "$baseUri/chained" -Discovery } | Should -Throw

            $requests.Path | Should -Be @('/chained', '/moved')
        }

        It 'does not take routing headers to a discovery redirect' {
            { Invoke-JiraRequest -Uri "$baseUri/moved" -Headers @{ 'X-Route' = 'blue' } -Discovery } | Should -Throw

            $requests.Path | Should -Be '/moved'
        }

        It 'does not take credentials to a redirect' {
            { Invoke-JiraRequest -Uri '/moved' -RequestContext $connection } | Should -Throw '*redirected the request*'

            $requests.Path | Should -Be '/moved'
        }

        It 'sends request headers once and keeps none in the session after <Outcome>' -ForEach @(
            @{ Outcome = 'success'; Resource = '/rest/api/2/first' }
            @{ Outcome = 'failure'; Resource = '/rest/api/2/missing' }
        ) {
            $null = Invoke-JiraRequest -Uri $Resource -Headers @{ 'X-Custom' = 'sentinel-header' } -RequestContext $connection -ErrorAction SilentlyContinue
            $connection.GetWebSession().Headers.Count | Should -Be 0

            $null = Invoke-JiraRequest -Uri '/rest/api/2/second' -RequestContext $connection

            $requests.Count | Should -Be 2
            $requests[0].Headers['Authorization'] | Should -Be 'Bearer sentinel-token'
            $requests[0].Headers['X-Custom'] | Should -Be 'sentinel-header'
            $requests[1].Headers['Authorization'] | Should -Be 'Bearer sentinel-token'
            $requests[1].Headers.ContainsKey('X-Custom') | Should -BeFalse
        }

        It 'returns a raw response without the request headers' {
            $response = Invoke-JiraRequest -Uri '/rest/api/2/first' -Headers @{ 'X-Custom' = 'sentinel-header' } -RawResponse -RequestContext $connection

            $requests[0].Headers['Authorization'] | Should -Be 'Bearer sentinel-token'
            $requests[0].Headers['X-Custom'] | Should -Be 'sentinel-header'
            $response.BaseResponse.RequestMessage.Headers | Where-Object { $_ } | Should -BeNullOrEmpty
            [Int]$response.StatusCode | Should -Be 200
            $response.Headers['Content-Type'] | Should -Be 'application/json'
            $response.Content | Should -Be '{"value":"sentinel-response"}'
        }

        It 'keeps request headers out of the error record after <Outcome>' -ForEach @(
            @{ Outcome = 'an HTTP error'; Refused = $false }
            @{ Outcome = 'a refused connection'; Refused = $true }
        ) {
            $uri = if ($Refused) { 'http://127.0.0.1:1/' } else { "$baseUri/missing" }
            $result = Invoke-JiraWebRequestSafely -SplatParameters @{
                Uri             = $uri
                Headers         = @{ Authorization = 'Bearer sentinel-token'; 'X-Custom' = 'sentinel-header' }
                UseBasicParsing = $true
                ErrorAction     = 'Stop'
            }

            $result.Exception.TargetObject.RequestUri.AbsoluteUri | Should -Be $uri
            $result.Exception.TargetObject.Headers | Where-Object { $_ } | Should -BeNullOrEmpty
            $result.WebResponse.RequestMessage.Headers | Where-Object { $_ } | Should -BeNullOrEmpty
            if (-not $Refused) { [Int]$result.WebResponse.StatusCode | Should -Be 404 }
        }

        It 'lists upload headers without logging the file contents or token value' {
            $file = Join-Path $TestDrive 'upload.txt'
            Set-Content -LiteralPath $file -Value 'sentinel-file'
            $output = Invoke-JiraRequest -Uri '/rest/api/2/upload' -Method Post -InFile $file -RequestContext $connection -Verbose 4>&1 |
                Where-Object { $_ -is [Management.Automation.VerboseRecord] } | Out-String

            $requests[0].Headers['Content-Type'] | Should -Match '^multipart/form-data'
            $requests[0].Headers['X-Atlassian-Token'] | Should -Be 'nocheck'
            $output | Should -Match "Content-Type='multipart/form-data'"
            $output | Should -Match 'X-Atlassian-Token=\[REDACTED\]'
            $output | Should -Not -Match 'sentinel|nocheck|Bearer'
        }

        It 'keeps sensitive header values and bodies out of the debug stream of authenticated requests' {
            $output = & {
                $DebugPreference = 'Continue'
                Invoke-JiraRequest -Uri '/rest/api/2/first' -Method Post -Body @{ body = 'sentinel-comment' } -Headers @{ 'X-Custom' = 'sentinel-header' } -RequestContext $connection
            } 5>&1 | Where-Object { $_ -is [Management.Automation.DebugRecord] } | Out-String

            $requests.Count | Should -Be 1
            $output | Should -Match 'Invoke-JiraRequest'
            ([Regex]::Matches($output, 'PSBoundParameters:')).Count | Should -Be 1
            $output | Should -Match 'Uri: /rest/api/2/first'
            $output | Should -Match 'Body: \[REDACTED\]'
            $output | Should -Match 'X-Custom=\[REDACTED\]'
            $output | Should -Not -Match 'sentinel|Bearer'
        }

        It 'writes only the effective headers to the <Stream> stream during discovery' -ForEach @(
            @{ Stream = 'debug'; RecordType = [Management.Automation.DebugRecord] }
            @{ Stream = 'verbose'; RecordType = [Management.Automation.VerboseRecord] }
        ) {
            $records = & {
                $DebugPreference = 'Continue'
                $VerbosePreference = 'Continue'
                Invoke-JiraRequest -Uri "$baseUri/_edge/tenant_info?sentinel-query" -Headers @{ 'X-Route' = 'sentinel-route' } -Discovery
            } 4>&1 5>&1 | Where-Object { $_ -is $RecordType }
            $output = $records | Out-String

            $requests[0].Path | Should -Be '/_edge/tenant_info'
            $requests[0].Headers.ContainsKey('Authorization') | Should -BeFalse
            $requests[0].Headers['X-Route'] | Should -Be 'sentinel-route'
            $requests[0].Headers['Accept'] | Should -Be 'application/json'
            $requests[0].Headers['Accept-Charset'] | Should -Be 'utf-8'
            @($records).Count | Should -Be 1
            $output | Should -Match 'Invoke-JiraRequest'
            $output | Should -Match "Accept='application/json'"
            $output | Should -Match 'X-Route=\[REDACTED\]'
            $output | Should -Not -Match 'sentinel|tenant_info|payload'
        }

        It 'sends a saved header named Keys alongside the other routing headers' {
            $headers = @{ Keys = 'yellow'; 'X-Route' = 'green' }
            $site = New-TestJiraConnection -Name special -BaseUri $baseUri -PersonalAccessToken sentinel-token -Headers $headers
            try {
                $null = Invoke-JiraMethod -Uri '/rest/api/2/first' -Connection $site
                $requests[0].Headers['Keys'] | Should -Be 'yellow'
                $requests[0].Headers['X-Route'] | Should -Be 'green'
            }
            finally { $site.Dispose() }
        }

        Context 'with saved server headers' {
            BeforeEach {
                $script:routed = New-TestJiraConnection -Name loopback-routed -BaseUri $baseUri -PersonalAccessToken sentinel-token -Headers @{ 'X-Route' = 'sentinel-route' }
            }

            AfterEach { $routed.Dispose() }

            It 'sends them with every request and lets one request override them' {
                $null = Invoke-JiraRequest -Uri '/rest/api/2/first' -RequestContext $routed
                $null = Invoke-JiraMethod -Uri '/rest/api/2/second' -Headers @{ 'x-route' = 'sentinel-override' } -Connection $routed
                $null = Invoke-JiraMethod -Uri '/rest/api/2/third' -Connection $routed
                { Get-JiraUser -All -Connection $routed } | Should -Throw '*Use -Query*'

                $requests.Count | Should -Be 4
                $requests[0].Headers['X-Route'] | Should -Be 'sentinel-route'
                $requests[1].Headers['X-Route'] | Should -Be 'sentinel-override'
                $requests[2].Headers['X-Route'] | Should -Be 'sentinel-route'
                $requests[3].Path | Should -Be '/rest/api/2/user/list'
                $requests[3].Headers['X-Route'] | Should -Be 'sentinel-route'
                $requests.Headers.Authorization | Should -Be (@('Bearer sentinel-token') * 4)
                $routed.GetWebSession().Headers.Count | Should -Be 0
                $connection.GetRequestHeaders([Uri]"$baseUri/rest/api/2/first").Count | Should -Be 0
            }

            It 'sends them again when a request is retried and traces each attempt' {
                Mock Start-Sleep { }
                Mock Write-Warning { }

                $output = & {
                    $VerbosePreference = 'Continue'
                    Invoke-JiraRequest -Uri '/rest/api/2/busy' -RequestContext $routed
                } 4>&1 | Where-Object { $_ -is [Management.Automation.VerboseRecord] } | Out-String

                $requests.Count | Should -Be 2
                $requests.Headers.'X-Route' | Should -Be @('sentinel-route', 'sentinel-route')
                ([Regex]::Matches($output, 'X-Route=\[REDACTED\]')).Count | Should -Be 2
                $output | Should -Not -Match 'sentinel'
            }

            It 'writes the effective headers once to the <Stream> stream without their secret values' -ForEach @(
                @{ Stream = 'debug'; RecordType = [Management.Automation.DebugRecord] }
                @{ Stream = 'verbose'; RecordType = [Management.Automation.VerboseRecord] }
            ) {
                $previousDefault = $global:PSDefaultParameterValues['Invoke-WebRequest:Headers']
                $global:PSDefaultParameterValues['Invoke-WebRequest:Headers'] = @{ 'X-Default' = 'sentinel-default' }
                $override = @{ 'X-Custom' = 'sentinel-header' }
                try {
                    $output = & {
                        $DebugPreference = 'Continue'
                        $VerbosePreference = 'Continue'
                        Invoke-JiraRequest -Uri '/rest/api/2/first' -Method Post -Body 'sentinel-body' -ContentType 'text/plain' -Headers $override -RequestContext $routed
                    } 4>&1 5>&1 | Where-Object { $_ -is $RecordType } | Out-String
                }
                finally {
                    if ($null -eq $previousDefault) { $global:PSDefaultParameterValues.Remove('Invoke-WebRequest:Headers') }
                    else { $global:PSDefaultParameterValues['Invoke-WebRequest:Headers'] = $previousDefault }
                }

                $requests[0].Headers['X-Default'] | Should -Be 'sentinel-default'
                $requests[0].Headers['X-Route'] | Should -Be 'sentinel-route'
                $requests[0].Headers['X-Custom'] | Should -Be 'sentinel-header'
                $override.Keys | Should -Be 'X-Custom'
                ([Regex]::Matches($output, 'Headers:')).Count | Should -Be 1
                $output | Should -Match '\[Invoke-JiraRequest\][^\r\n]*PSBoundParameters'
                $output | Should -Match "Accept='application/json'"
                $output | Should -Match "Content-Type='text/plain'"
                foreach ($name in 'Accept-Charset', 'Authorization', 'X-Default', 'X-Route', 'X-Custom') {
                    $output | Should -Match "$name=\[REDACTED\]"
                }
                $output | Should -Not -Match 'sentinel|Bearer'
            }
        }

        It 'explains a missing Data Center user enumeration endpoint' {
            { Get-JiraUser -All -Connection $connection } | Should -Throw '*Use -Query*'
            $requests[0].Path | Should -Be '/rest/api/2/user/list'
        }
    }
}

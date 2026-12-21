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

        It 'keeps headers and bodies out of the debug stream of authenticated requests' {
            $output = & {
                $DebugPreference = 'Continue'
                Invoke-JiraRequest -Uri '/rest/api/2/first' -Method Post -Body @{ body = 'sentinel-comment' } -Headers @{ 'X-Custom' = 'sentinel-header' } -RequestContext $connection
            } 5>&1 | Where-Object { $_ -is [Management.Automation.DebugRecord] } | Out-String

            $requests.Count | Should -Be 1
            $output | Should -Match 'Invoke-JiraRequest'
            $output | Should -Not -Match 'sentinel|Bearer'
        }

        It 'writes no native debug output during discovery' {
            $output = & {
                $DebugPreference = 'Continue'
                Invoke-JiraRequest -Uri "$baseUri/_edge/tenant_info" -Discovery
            } 5>&1 | Where-Object { $_ -is [Management.Automation.DebugRecord] }

            $requests[0].Path | Should -Be '/_edge/tenant_info'
            $requests[0].Headers.ContainsKey('Authorization') | Should -BeFalse
            $output | Should -BeNullOrEmpty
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

            It 'sends them again when a request is retried' {
                Mock Start-Sleep { }
                Mock Write-Warning { }

                $null = Invoke-JiraRequest -Uri '/rest/api/2/busy' -RequestContext $routed

                $requests.Count | Should -Be 2
                $requests.Headers.'X-Route' | Should -Be @('sentinel-route', 'sentinel-route')
            }

            It 'keeps them out of the debug stream' {
                $output = & {
                    $DebugPreference = 'Continue'
                    Invoke-JiraRequest -Uri '/rest/api/2/first' -RequestContext $routed
                } 5>&1 | Where-Object { $_ -is [Management.Automation.DebugRecord] } | Out-String

                $requests[0].Headers['X-Route'] | Should -Be 'sentinel-route'
                $output | Should -Not -Match 'sentinel'
            }
        }

        It 'explains a missing Data Center user enumeration endpoint' {
            { Get-JiraUser -All -Connection $connection } | Should -Throw '*Use -Query*'
            $requests[0].Path | Should -Be '/rest/api/2/user/list'
        }
    }
}

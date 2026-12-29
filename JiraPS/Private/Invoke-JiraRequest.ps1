function Invoke-JiraRequest {
    <#
    .SYNOPSIS
        Execute a Jira request through the shared authenticated transport.
    .DESCRIPTION
        Public commands own connection selection and confirmation.
        This helper handles URI resolution, request encoding, safe retries, caching and response processing.
        Discovery is an unauthenticated, creation-time GET, the only request that follows a redirect.
        Its result has the address that answered in ResponseUri.
    #>
    [CmdletBinding(SupportsPaging, PositionalBinding = $false, DefaultParameterSetName = 'Authenticated')]
    param(
        [Parameter(Mandatory)]
        [Uri]$Uri,
        [Microsoft.PowerShell.Commands.WebRequestMethod]$Method = 'Get',
        [Object]$Body,
        [String]$ContentType,
        [Hashtable]$Headers = @{},
        [Hashtable]$GetParameter = @{},
        [Switch]$Paging,
        [ValidateRange(1, [int]::MaxValue)]
        [Int]$PageSize = $script:DefaultPageSize,
        [String]$InFile,
        [String]$OutFile,
        [Switch]$RawResponse,
        [String]$OutputType,
        [String]$CacheKey,
        [TimeSpan]$CacheExpiry = [TimeSpan]::FromHours(1),
        [Switch]$BypassCache,
        [ValidateRange(0, [int]::MaxValue)]
        [Int]$TimeoutSec = 100,
        [Parameter(Mandatory, ParameterSetName = 'Authenticated')]
        [ValidateNotNull()]
        [AtlassianPS.Connection]$RequestContext,
        [System.Management.Automation.PSCmdlet]$Cmdlet = $PSCmdlet,
        [Int]$_RetryCount = 0,
        [Parameter(Mandatory, ParameterSetName = 'Discovery')]
        [Switch]$Discovery
    )

    $traceDebug = $DebugPreference -notin 'SilentlyContinue', 'Ignore'

    if ($PSCmdlet.ParameterSetName -eq 'Discovery') {
        # No connection exists yet, so the caller's Invoke-WebRequest defaults must not add credentials or sessions.
        $PSDefaultParameterValues = @{}
        $parameters = @{
            Uri                = $Uri
            Method             = 'Get'
            Headers            = (Join-Hashtable -Hashtable $script:DefaultHeaders, $Headers)
            # Invoke-WebRequest would send the supplied headers to the redirect target too.
            # Without headers it follows one redirect, because Windows PowerShell would also follow a chain through plain HTTP and hide it.
            MaximumRedirection = if ($Headers.PSBase.Count) { 0 } else { 1 }
            UseBasicParsing    = $true
            TimeoutSec         = 30
            ErrorAction        = 'Stop'
            Verbose            = $false
            Debug              = $false
        }
        if ($traceDebug) { Write-AtlassianDebugMessage -BoundParameters @{ Headers = $parameters.Headers } }
        $previousProtocol = Set-TlsLevel -Tls12
        $timer = [Diagnostics.Stopwatch]::StartNew()
        $outcome = 'no response'
        try {
            $response = Microsoft.PowerShell.Utility\Invoke-WebRequest @parameters
            $outcome = "HTTP $([int]$response.StatusCode)"
        }
        catch {
            if ($_.Exception.Response) { $outcome = "HTTP $([int]$_.Exception.Response.StatusCode)" }
            # Windows PowerShell reports a redirect that it does not follow without the response.
            elseif ($_.FullyQualifiedErrorId -like 'MaximumRedirectExceeded*') { $outcome = 'redirected' }
            throw
        }
        finally {
            Set-TlsLevel -Revert $previousProtocol
            Write-AtlassianVerboseMessage "Get $($Uri.GetLeftPart([UriPartial]::Path)): $outcome in $($timer.ElapsedMilliseconds) ms"
        }
        if ([int]$response.StatusCode -ne 200 -or $response.Headers['Content-Type'] -notmatch 'application/json') {
            throw 'Expected a successful JSON discovery response.'
        }
        # Windows PowerShell and PowerShell 7 keep the final address in different properties.
        $responseUri = if ($response.BaseResponse.ResponseUri) {
            $response.BaseResponse.ResponseUri
        }
        else {
            $response.BaseResponse.RequestMessage.RequestUri
        }
        $result = $response.Content | ConvertFrom-Json -ErrorAction Stop
        return ($result | Add-Member -NotePropertyName ResponseUri -NotePropertyValue $responseUri -Force -PassThru)
    }

    # A candidate connection only proves its credentials before it is registered.
    if ($RequestContext.State -eq 'Candidate' -and
        ($Method -ne 'Get' -or $Uri.OriginalString -notin @('/rest/api/2/serverInfo', '/rest/api/2/myself'))
    ) {
        throw 'Unregistered candidates are restricted to creation-time Jira validation GETs.'
    }
    if ($InFile -and $PSBoundParameters.ContainsKey('Body')) { throw 'An attachment upload cannot also supply Body.' }
    if ($Paging -and $PSCmdlet.PagingParameters.First -eq 0 -and -not $PSCmdlet.PagingParameters.IncludeTotalCount) { return }

    $resource = Resolve-JiraRequestContext -Uri $Uri -RequestContext $RequestContext -GetParameter $GetParameter -DefaultPageSize $PageSize -Paging:$Paging -Cmdlet $PSCmdlet
    # Retries and later pages are requested with these bound parameters, so they keep the resolved query and path.
    $PSBoundParameters['GetParameter'] = $resource.GetParameter
    if ($Paging) { $PSBoundParameters['Uri'] = $resource.Uri }

    # The connection owns authentication; a default that sets credentials or sessions would bypass or duplicate it.
    $PSDefaultParameterValues = Resolve-DefaultParameterValue -Reference $global:PSDefaultParameterValues -CommandName 'Invoke-WebRequest'
    $authenticationParameters = @('Credential', 'Certificate', 'CertificateThumbprint', 'UseDefaultCredentials', 'WebSession', 'SessionVariable', 'SV', 'Authentication', 'Token', 'PreserveAuthorizationOnRedirect')
    foreach ($key in $PSDefaultParameterValues.Keys) {
        # PowerShell binds the parameter part of a default as a wildcard pattern and ignores surrounding spaces and quotes.
        if ($authenticationParameters -like $key.Split(':')[1].Trim(" `t`"'")) {
            throw "Remove conflicting low-level authentication default $key and use Jira authentication parameters."
        }
    }
    # The connection returns its saved headers only for the authority it was created for, so the Cloud gateway and foreign hosts get none.
    $connectionHeaders = $RequestContext.GetRequestHeaders($resource.PaginatedUri)
    $callerDefaultHeaders = $PSDefaultParameterValues['Invoke-WebRequest:Headers']
    foreach ($headerSet in @($Headers, $callerDefaultHeaders, $connectionHeaders)) {
        if ($headerSet -and @($headerSet.PSBase.Keys | Where-Object { $_ -match '^(Authorization|Proxy-Authorization|Cookie|Cookie2)$' }).Count) {
            throw 'Authentication headers are unsupported. Use the Jira authentication parameters.'
        }
    }

    $fullCacheKey = if ($CacheKey -and $RequestContext.State -eq 'Active' -and -not ($RawResponse -or $OutFile)) {
        '{0}:{1}:{2}' -f $RequestContext.InstanceId, $resource.PaginatedUri.AbsoluteUri, $CacheKey
    }
    $cached = Get-JiraCachedResponse -CacheKey $fullCacheKey -Method $Method -BypassCache:$BypassCache
    $responseParameters = @{
        CacheKey        = $fullCacheKey
        CacheExpiry     = $CacheExpiry
        Method          = $Method
        Paging          = $Paging
        RawResponse     = $RawResponse
        OutFile         = $OutFile
        BoundParameters = $PSBoundParameters
        Cmdlet          = $Cmdlet
    }
    if ($cached) {
        Resolve-JiraWebResponse @responseParameters -CachedResponse $cached.Data
        return
    }

    $request = @{
        Uri                = $resource.PaginatedUri
        Method             = $Method
        Headers            = (Join-Hashtable -Hashtable $script:DefaultHeaders, $callerDefaultHeaders, $connectionHeaders, $Headers)
        RequestContext     = $RequestContext
        TimeoutSec         = $TimeoutSec
        DefaultContentType = $script:DefaultContentType
    }
    foreach ($key in @('Body', 'ContentType', 'InFile', 'OutFile')) {
        if ($PSBoundParameters.ContainsKey($key)) { $request[$key] = $PSBoundParameters[$key] }
    }
    $splat = New-JiraWebRequestSplat @request

    if ($traceDebug) {
        # Trace the headers that are sent, including defaults, routing, authorization and content type, instead of the caller's Headers and ContentType.
        $sentHeaders = $splat.Headers.Clone()
        if ($splat.InFile) {
            # Both upload wrappers add these headers and generate the multipart boundary at send time.
            $sentHeaders['X-Atlassian-Token'] = 'nocheck'
            $sentHeaders['Content-Type'] = 'multipart/form-data'
        }
        elseif ($splat.ContentType) { $sentHeaders['Content-Type'] = $splat.ContentType }

        # Configuration redacts every header value except Accept and Content-Type, and the Body.
        $traceParameters = @{} + $PSBoundParameters
        $traceParameters.Remove('ContentType')
        $traceParameters['Headers'] = $sentHeaders
        # Configuration writes a hashtable as its type name, so the query is traced as a string.
        $traceParameters.Remove('GetParameter')
        $traceParameters['Query'] = Protect-JiraQuery -Query $splat.Uri.Query
        Write-AtlassianDebugMessage -BoundParameters $traceParameters
    }

    $timer = [Diagnostics.Stopwatch]::StartNew()
    $result = Invoke-JiraWebRequestSafely -SplatParameters $splat
    $webResponse = $result.WebResponse
    # Windows PowerShell reports a redirect as an error without a response.
    $redirected = $result.Exception.FullyQualifiedErrorId -like 'MaximumRedirectExceeded*'
    $outcome = if ($webResponse) { "HTTP $([int]$webResponse.StatusCode)" } elseif ($redirected) { 'redirected' } else { 'no response' }
    Write-AtlassianVerboseMessage -Cmdlet $Cmdlet "$Method $($splat.Uri.GetLeftPart([UriPartial]::Path)): $outcome in $($timer.ElapsedMilliseconds) ms"
    if ($redirected -or ($webResponse -and [int]$webResponse.StatusCode -ge 300 -and [int]$webResponse.StatusCode -lt 400)) {
        throw 'Jira redirected the request. Use the final product endpoint to create a new connection.'
    }

    # Only idempotent methods are retried, so a write is never sent twice.
    $maxRetries = if ($Method -in @('Get', 'Head', 'Options')) { 3 } else { 0 }
    if (Test-ServerResponse -InputObject $webResponse -Cmdlet $Cmdlet -RetryCount $_RetryCount -MaxRetries $maxRetries) {
        $PSBoundParameters['_RetryCount'] = $_RetryCount + 1
        Invoke-JiraRequest @PSBoundParameters
        return
    }
    if ($script:JiraResponseHeaderLogConfiguration) {
        try { Write-JiraResponseHeaderLog -InputObject $webResponse }
        catch { Write-AtlassianDebugMessage -Cmdlet $Cmdlet "Failed to log response headers: $_" }
    }
    Resolve-JiraWebResponse @responseParameters -WebResponse $webResponse -Exception $result.Exception
}

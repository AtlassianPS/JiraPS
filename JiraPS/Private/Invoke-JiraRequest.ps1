function Invoke-JiraRequest {
    <#
    .SYNOPSIS
        Execute a Jira request through the shared authenticated transport.
    .DESCRIPTION
        Public commands own connection selection and confirmation.
        This helper handles URI resolution, request encoding, safe retries, caching and response processing.
        Discovery is an unauthenticated, creation-time GET with redirects disabled.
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

    if ($PSCmdlet.ParameterSetName -eq 'Discovery') {
        if (-not $Discovery) { throw 'Supply -Discovery to request unauthenticated endpoint discovery.' }
        $PSDefaultParameterValues = @{}
        $parameters = @{
            Uri                = $Uri
            Method             = 'Get'
            Headers            = (Join-Hashtable -Hashtable $Headers, @{ Accept = 'application/json' })
            MaximumRedirection = 0
            UseBasicParsing    = $true
            TimeoutSec         = 30
            ErrorAction        = 'Stop'
            Verbose            = $false
            Debug              = $false
        }
        Write-DebugMessage -BoundParameters @{ Headers = $parameters.Headers }
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -BoundParameters @{ Headers = $parameters.Headers } -Cmdlet $PSCmdlet -Verbose:($VerbosePreference -notin 'SilentlyContinue', 'Ignore')
        $previousProtocol = Set-TlsLevel -Tls12
        try { $response = Microsoft.PowerShell.Utility\Invoke-WebRequest @parameters }
        finally { Set-TlsLevel -Revert $previousProtocol }
        if ([int]$response.StatusCode -ne 200 -or $response.Headers['Content-Type'] -notmatch 'application/json') {
            throw 'Expected a successful JSON discovery response.'
        }
        return ($response.Content | ConvertFrom-Json -ErrorAction Stop)
    }

    if ($RequestContext.State -eq 'Candidate' -and
        ($Method -ne 'Get' -or $Uri.OriginalString -notin @('/rest/api/2/serverInfo', '/rest/api/2/myself'))
    ) {
        throw 'Unregistered candidates are restricted to creation-time Jira validation GETs.'
    }
    if ($InFile -and $PSBoundParameters.ContainsKey('Body')) { throw 'An attachment upload cannot also supply Body.' }
    if ($Paging -and $PSCmdlet.PagingParameters.First -eq 0 -and -not $PSCmdlet.PagingParameters.IncludeTotalCount) { return }

    # The effective headers are traced before sending, so the caller's partial set is left out here.
    if ($DebugPreference -notin 'SilentlyContinue', 'Ignore') {
        $traceParameters = @{} + $PSBoundParameters
        $traceParameters.Remove('Headers')
        $traceParameters.Remove('ContentType')
        Write-DebugMessage -BoundParameters $traceParameters
    }
    $resource = Resolve-JiraRequestContext -Uri $Uri -RequestContext $RequestContext -GetParameter $GetParameter -DefaultPageSize $PageSize -Paging:$Paging -Cmdlet $PSCmdlet
    $PSBoundParameters['GetParameter'] = $resource.GetParameter
    if ($Paging) { $PSBoundParameters['Uri'] = $resource.Uri }

    $PSDefaultParameterValues = Resolve-DefaultParameterValue -Reference $global:PSDefaultParameterValues -CommandName 'Invoke-WebRequest'
    foreach ($key in $PSDefaultParameterValues.Keys) {
        if ($key -match ':(Credential|Certificate|CertificateThumbprint|UseDefaultCredentials|WebSession|SessionVariable|Authentication|Token|PreserveAuthorizationOnRedirect)$') {
            throw "Remove conflicting low-level authentication default $key and use Jira authentication parameters."
        }
    }
    # The connection returns its saved headers only for the authority it was created for, so the Cloud gateway and foreign hosts get none.
    $connectionHeaders = $RequestContext.GetRequestHeaders($resource.PaginatedUri)
    foreach ($headerSet in @($Headers, $PSDefaultParameterValues['Invoke-WebRequest:Headers'], $connectionHeaders)) {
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
        CommandName     = $Cmdlet.MyInvocation.MyCommand.Name
    }
    if ($cached) {
        Resolve-JiraWebResponse @responseParameters -CachedResponse $cached.Data
        return
    }

    $request = @{
        Uri                = $resource.PaginatedUri
        Method             = $Method
        Headers            = (Join-Hashtable -Hashtable $script:DefaultHeaders, $PSDefaultParameterValues['Invoke-WebRequest:Headers'], $connectionHeaders, $Headers)
        RequestContext     = $RequestContext
        TimeoutSec         = $TimeoutSec
        DefaultContentType = $script:DefaultContentType
    }
    foreach ($key in @('Body', 'ContentType', 'InFile', 'OutFile')) {
        if ($PSBoundParameters.ContainsKey($key)) { $request[$key] = $PSBoundParameters[$key] }
    }
    $splat = New-JiraWebRequestSplat @request
    if ($DebugPreference -notin 'SilentlyContinue', 'Ignore' -or $VerbosePreference -notin 'SilentlyContinue', 'Ignore') {
        $effectiveHeaders = $splat.Headers.Clone()
        if ($splat.InFile) {
            # Both upload wrappers add these headers and generate the multipart boundary at send time.
            $effectiveHeaders['X-Atlassian-Token'] = '[REDACTED]'
            $effectiveHeaders['Content-Type'] = 'multipart/form-data'
        }
        elseif ($splat.ContentType) { $effectiveHeaders['Content-Type'] = $splat.ContentType }
        Write-DebugMessage -BoundParameters @{ Headers = $effectiveHeaders }
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -BoundParameters @{ Headers = $effectiveHeaders } -Cmdlet $PSCmdlet -Verbose:($VerbosePreference -notin 'SilentlyContinue', 'Ignore')
    }
    Write-Verbose "[$($Cmdlet.MyInvocation.MyCommand.Name)] $Method $($splat.Uri.GetLeftPart([UriPartial]::Path))"
    $result = Invoke-JiraWebRequestSafely -SplatParameters $splat
    $webResponse = $result.WebResponse
    if ($webResponse -and [int]$webResponse.StatusCode -ge 300 -and [int]$webResponse.StatusCode -lt 400) {
        throw 'Jira redirected the request. Use the final product endpoint to create a new connection.'
    }
    $maxRetries = if ($Method -in @('Get', 'Head', 'Options')) { 3 } else { 0 }
    if (Test-ServerResponse -InputObject $webResponse -Cmdlet $Cmdlet -RetryCount $_RetryCount -MaxRetries $maxRetries) {
        $PSBoundParameters['_RetryCount'] = $_RetryCount + 1
        Invoke-JiraRequest @PSBoundParameters
        return
    }
    if ($script:JiraResponseHeaderLogConfiguration) {
        try { Write-JiraResponseHeaderLog -InputObject $webResponse }
        catch { Write-Debug "[$($Cmdlet.MyInvocation.MyCommand.Name)] Failed to log response headers: $_" }
    }
    Resolve-JiraWebResponse @responseParameters -WebResponse $webResponse -Exception $result.Exception
}

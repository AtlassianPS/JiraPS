function Invoke-PaginatedRequest {
    <#
    .SYNOPSIS
        Emit items from supported Jira offset or GET token pagination responses.
    .DESCRIPTION
        Offset pagination applies Skip on the server.
        Enhanced-search token pagination skips items locally and follows nextPageToken in the query.
        Public commands and cached requests share this same item processing.
    #>
    [CmdletBinding(SupportsPaging)]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.Connection]$RequestContext,
        [String]$CacheKey,
        [TimeSpan]$CacheExpiry = [TimeSpan]::FromHours(1),
        [Switch]$BypassCache,
        [Int]$TimeoutSec = 100,
        [Int]$_RetryCount = 0,
        [Parameter(Mandatory)]
        [Uri]$Uri,
        [Microsoft.PowerShell.Commands.WebRequestMethod]$Method = 'Get',
        [Object]$Body,
        [String]$ContentType,
        [Hashtable]$Headers = @{},
        [Hashtable]$GetParameter = @{},
        [Switch]$Paging,
        [Int]$PageSize = $script:DefaultPageSize,
        [String]$InFile,
        [String]$OutFile,
        [String]$OutputType,
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [Object]$Response,
        [System.Management.Automation.PSCmdlet]$Cmdlet = $PSCmdlet
    )

    $first = $PSCmdlet.PagingParameters.First

    # The user search endpoints return a bare array without paging metadata; every other endpoint wraps its items.
    $isBareArray = $Uri.AbsolutePath -match '/rest/api/[23]/users?/search$'
    # Token paging continues from a value in the previous response, so it cannot start at an offset.
    $tokenParameter, $tokenProperty = if ($Uri.AbsolutePath -match '/rest/api/2/user/list$') { 'cursor', 'nextCursor' }
    elseif ($Uri.AbsolutePath -match '/rest/api/[23]/search/jql$' -or $Response.PSObject.Properties.Name -contains 'nextPageToken') {
        'nextPageToken', 'nextPageToken'
    }
    $isTokenPaged = [bool]$tokenParameter
    if ($isTokenPaged -and $Method -ne 'Get') { throw 'Automatic token pagination supports GET query parameters. Manage body-based continuation explicitly.' }

    # Later pages repeat this request with only the paging query changed.
    $nextPageRequest = @{} + $PSBoundParameters
    foreach ($key in @('Paging', 'Skip', 'IncludeTotalCount', 'First', 'Response', '_RetryCount')) { $null = $nextPageRequest.Remove($key) }
    $nextPageRequest['GetParameter'] = $GetParameter.Clone()

    # Offset paging skips on the server through startAt; token paging must skip items locally.
    if ($isTokenPaged) {
        $null = $nextPageRequest.GetParameter.Remove('startAt')
        $skipRemaining = $PSCmdlet.PagingParameters.Skip
        $seenTokens = [Collections.Generic.HashSet[String]]::new([StringComparer]::Ordinal)
        if ($GetParameter[$tokenParameter]) { $null = $seenTokens.Add([String]$GetParameter[$tokenParameter]) }
    }
    else {
        $skipRemaining = 0
        $offset = if ($GetParameter.ContainsKey('startAt')) { [long]$GetParameter['startAt'] } else { [long]$PSCmdlet.PagingParameters.Skip }
    }

    if ($PSCmdlet.PagingParameters.IncludeTotalCount) {
        if (-not $isBareArray -and $null -ne $Response.total) { $PSCmdlet.PagingParameters.NewTotalCount($Response.total, 1.0) }
        else { $PSCmdlet.PagingParameters.NewTotalCount(0, 0.0) }
    }

    $emitted = 0
    while ($null -ne $Response) {
        if ($isBareArray) { $items = @($Response) }
        else {
            $containerNames = @($script:PagingContainers | Where-Object { $Response.PSObject.Properties[$_] })
            $container = if ($containerNames.Count -eq 1) { $containerNames[0] }
            if (-not $container -or ($null -ne $Response.$container -and $Response.$container -isnot [Array])) {
                throw 'Unsupported or ambiguous Jira paging response. Use an endpoint with a supported item array, or manage continuation explicitly.'
            }
            if (-not $isTokenPaged -and -not @('startAt', 'maxResults', 'total', 'isLast' | Where-Object { $Response.PSObject.Properties[$_] }).Count) {
                throw 'Jira did not return recognized paging metadata. Manage continuation explicitly.'
            }
            $items = @(if ($null -ne $Response.$container) { $Response.$container })
        }
        $pageCount = $items.Count
        # A token page can be empty while a later page still has items.
        if ($first -eq 0 -or (-not $pageCount -and -not $isTokenPaged)) { break }

        if ($skipRemaining) {
            $skipOnPage = [Math]::Min($skipRemaining, $pageCount)
            $items = @($items | Select-Object -Skip $skipOnPage)
            $skipRemaining -= $skipOnPage
        }
        if ($items.Count -gt $first - $emitted) { $items = @($items | Select-Object -First ($first - $emitted)) }
        if ($items.Count) { Convert-Result -InputObject $items -OutputType $OutputType }
        $emitted += $items.Count
        if ((-not $isBareArray -and $Response.isLast -eq $true) -or $emitted -ge $first) { break }

        if ($isTokenPaged) {
            $token = $Response.$tokenProperty
            if (-not $token) { break }
            if (-not $seenTokens.Add([String]$token)) { throw 'Jira repeated a pagination token. Stopped to avoid requesting the same page indefinitely.' }
            $nextPageRequest.GetParameter[$tokenParameter] = $token
        }
        else {
            # Jira may cap maxResults below the requested size, so a short page is judged against the size it reports.
            $pageSizeLimit = if (-not $isBareArray -and [int]$Response.maxResults -gt 0) { [int]$Response.maxResults }
            elseif ($GetParameter.ContainsKey('maxResults')) { [int]$GetParameter['maxResults'] }
            else { $PageSize }
            $pageStart = if (-not $isBareArray -and $null -ne $Response.startAt) { [long]$Response.startAt } else { $offset }
            $offset = $pageStart + $pageCount
            if (-not $isBareArray -and $null -ne $Response.total -and $offset -ge $Response.total) { break }
            if ($pageCount -lt $pageSizeLimit) { break }

            $nextPageRequest.GetParameter['startAt'] = $offset
            if ($first - $emitted -lt $pageSizeLimit) { $nextPageRequest.GetParameter['maxResults'] = $first - $emitted }
        }
        $Response = Invoke-JiraRequest @nextPageRequest
        if ($null -eq $Response) {
            Write-Warning "[$($MyInvocation.MyCommand.Name)] Received null response during pagination; stopping pagination with $emitted results collected"
        }
        elseif (-not $isTokenPaged -and -not $isBareArray -and $null -ne $Response.startAt -and [long]$Response.startAt -lt $offset) {
            throw 'Jira repeated a page instead of returning the next one. Stopped to avoid returning the same results again.'
        }
    }
}

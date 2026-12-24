function Resolve-JiraWebResponse {
    <#
    .SYNOPSIS
        Process fresh and cached Jira responses through the same output path.
    #>
    [CmdletBinding()]
    param(
        $WebResponse,

        $Exception,

        $CachedResponse,

        [Switch]
        $RawResponse,

        [String]
        $OutFile,

        [String]
        $CacheKey,

        [Microsoft.PowerShell.Commands.WebRequestMethod]
        $Method = "GET",

        [TimeSpan]
        $CacheExpiry = [TimeSpan]::FromHours(1),

        [Switch]
        $Paging,

        [Hashtable]
        $BoundParameters = @{},

        [Parameter( Mandatory )]
        [ValidateNotNullOrEmpty()]
        [System.Management.Automation.PSCmdlet]
        $Cmdlet,

        [String]
        $CommandName = "Invoke-JiraRequest"
    )

    $fromCache = $PSBoundParameters.ContainsKey('CachedResponse')
    if (-not $fromCache -and -not $WebResponse) {
        if ($Exception) {
            WriteError -ErrorRecord $Exception -ErrorId $Exception.FullyQualifiedErrorId -Category $Exception.CategoryInfo.Category -Cmdlet $Cmdlet
        }
        else { AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "No Web result object was returned from. This is unusual!" }
        return
    }

    # In PowerShellCore (v6+) the StatusCode of an exception is somewhere else
    if (-not ($statusCode = $WebResponse.StatusCode)) { $statusCode = $WebResponse.Exception.Response.StatusCode }
    AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Status code: $($statusCode)"

    if (-not $fromCache -and [int]$statusCode -ge 400) {
        Resolve-ErrorWebResponse -Exception $Exception -StatusCode ([Net.HttpStatusCode][int]$statusCode) -Cmdlet $Cmdlet
        return
    }

    if ($RawResponse) { return $WebResponse }
    if ($OutFile) { return (Get-Item -LiteralPath $OutFile -ErrorAction Stop) }
    if (-not $fromCache -and -not $WebResponse.Content) {
        # No content, although statusCode < 400
        # This could be wanted behavior of the API
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "No content was returned from."
        return
    }

    $response = if ($fromCache) { $CachedResponse }
    else {
        try { ConvertFrom-Json -InputObject ([Text.Encoding]::UTF8.GetString($WebResponse.RawContentStream.ToArray())) -ErrorAction Stop }
        catch { throw 'Jira did not return valid JSON. Use -RawResponse to inspect the response or -OutFile to save its bytes.' }
    }

    # ConvertFrom-Json yields $null (PS7+) or @() (PS5.1) for an empty JSON array ("[]"); only cache when there is actual content.
    # Check both null and empty collection to handle cross-version differences.
    if (-not $fromCache -and $null -ne $response -and @($response).Count -gt 0) {
        Set-JiraCachedResponse -CacheKey $CacheKey -Method $Method -Response $response -CacheExpiry $CacheExpiry
    }

    if ($Paging) { Invoke-PaginatedRequest -Response $response @BoundParameters } else { $response }
}

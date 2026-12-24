function Resolve-JiraResourceUri {
    <#
    .SYNOPSIS
        Resolve a resource against its connection and reject foreign endpoints and path escapes.
    #>
    [CmdletBinding()]
    [OutputType( [Uri] )]
    param(
        [Parameter( Mandatory )]
        [Uri]
        $Uri,

        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $RequestContext
    )

    $raw = $Uri.OriginalString.Split('?', 2)[0]
    if ($Uri.OriginalString.Contains('#') -or
        ($Uri.IsAbsoluteUri -and ($Uri.Fragment -or $Uri.UserInfo))
    ) {
        throw 'Jira resource URI contains an unsupported path escape, fragment or user information.'
    }

    # A dot segment, a backslash or an encoded dot or slash can move the request out of the connection's base path,
    # such as the Cloud gateway's /ex/jira/<cloudId>, once a proxy or the server normalizes it, while it still carries the connection's credentials.
    # The path is decoded until it stops changing, so double-encoded forms such as %252e are rejected too.
    $pathToCheck = $raw
    do {
        if ($pathToCheck.Contains('\') -or $pathToCheck -match '(?i)%2e|%2f|%5c|(?:^|/)\.\.(?:/|$)') {
            throw 'Jira resource URI contains an unsupported path escape, fragment or user information.'
        }

        $decodedPath = [Uri]::UnescapeDataString($pathToCheck)
        $pathChanged = $decodedPath -cne $pathToCheck
        $pathToCheck = $decodedPath
    } while ($pathChanged)

    $base = $RequestContext.BaseUri
    if (-not $Uri.IsAbsoluteUri) {
        if (-not $raw.StartsWith('/') -or $raw.StartsWith('//') -or $raw.StartsWith('/ex/') -or $raw.Contains('#')) { throw 'Relative Jira resource URI must start with one slash.' }
        return [Uri]($base.AbsoluteUri.TrimEnd('/') + $Uri.OriginalString)
    }

    $prefix = $base.AbsolutePath.TrimEnd('/')
    if ($Uri.GetLeftPart('Authority') -eq $base.GetLeftPart('Authority') -and
        (-not $prefix -or $Uri.AbsolutePath -eq $prefix -or $Uri.AbsolutePath.StartsWith($prefix + '/', [StringComparison]::Ordinal))
    ) {
        return $Uri
    }

    # Links in Jira's responses name the site, which can have another address than the endpoint.
    # The request goes to the endpoint, so the site address never receives the credentials.
    $site = $RequestContext.SiteUri
    if ($site -and $Uri.GetLeftPart('Authority') -eq $site.GetLeftPart('Authority')) {
        $sitePath = $site.AbsolutePath.TrimEnd('/')
        # The Cloud gateway serves only the site's REST API.
        $servedPath = if ($RequestContext.CloudId) { "$sitePath/rest/" } else { "$sitePath/" }
        if ($Uri.AbsolutePath.StartsWith($servedPath, [StringComparison]::Ordinal)) {
            return [Uri]($base.AbsoluteUri.TrimEnd('/') + $Uri.PathAndQuery.Substring($sitePath.Length))
        }
    }

    throw 'Jira resource URI does not belong to the selected connection endpoint.'
}

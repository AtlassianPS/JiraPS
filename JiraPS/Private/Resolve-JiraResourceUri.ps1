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

    $site = $RequestContext.SiteUri
    if ($RequestContext.CloudId -and $site -and
        $Uri.GetLeftPart('Authority') -eq $site.GetLeftPart('Authority') -and
        $Uri.AbsolutePath.StartsWith('/rest/', [StringComparison]::Ordinal)
    ) {
        return [Uri]($base.AbsoluteUri.TrimEnd('/') + $Uri.PathAndQuery)
    }

    $prefix = $base.AbsolutePath.TrimEnd('/')
    if ($Uri.GetLeftPart('Authority') -ne $base.GetLeftPart('Authority') -or
        ($prefix -and $Uri.AbsolutePath -ne $prefix -and
        -not $Uri.AbsolutePath.StartsWith($prefix + '/', [StringComparison]::Ordinal)
        )
    ) {
        throw 'Jira resource URI does not belong to the selected connection endpoint.'
    }

    $Uri
}

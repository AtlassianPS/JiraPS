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
        $resource = $Uri.OriginalString
    }
    else {
        # A link can name the endpoint, the site address from Jira's responses, or the address the user connected to, such as a Cloud custom domain.
        # The request always goes to the endpoint, so the other addresses never receive the credentials.
        # On a shared host one address can lie below another, such as / and /tracker, so the longest matching path decides.
        $matchedPath = $null
        foreach ($address in @($base, $RequestContext.SiteUri, $RequestContext.Uri)) {
            if (-not $address -or $Uri.GetLeftPart('Authority') -ne $address.GetLeftPart('Authority')) { continue }

            $addressPath = $address.AbsolutePath.TrimEnd('/')
            # The Cloud gateway serves only the site's REST API.
            $servedPath = if ($RequestContext.CloudId -and $address -ne $base) { "$addressPath/rest/" } else { "$addressPath/" }
            if ("$($Uri.AbsolutePath)/".StartsWith($servedPath, [StringComparison]::Ordinal) -and
                ($null -eq $matchedPath -or $addressPath.Length -gt $matchedPath.Length)
            ) {
                $matchedPath = $addressPath
            }
        }
        if ($null -eq $matchedPath) { throw 'Jira resource URI does not belong to the selected connection endpoint.' }

        $resource = $Uri.PathAndQuery.Substring($matchedPath.Length)
    }

    # Another Jira can run below this one on the same host, such as /tracker below /, and must not receive this connection's credentials.
    if ($resource.Split('?', 2)[0] -match '^/(?!(?:rest|secure)/).+/(?:rest|secure/attachment)/') { throw 'Jira resource URI does not belong to the selected connection endpoint.' }

    [Uri]($base.AbsoluteUri.TrimEnd('/') + $resource)
}

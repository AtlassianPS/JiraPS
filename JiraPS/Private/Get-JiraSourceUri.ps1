function Get-JiraSourceUri {
    <#
    .SYNOPSIS
        Return the site address to record on objects that have no URL of their own.

    .DESCRIPTION
        A Cloud gateway connection records its site, so a direct connection to the same site accepts the object.
    #>
    [CmdletBinding()]
    [OutputType( [Uri] )]
    param(
        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $RequestContext
    )

    if ($RequestContext.SiteUri) { $RequestContext.SiteUri } else { $RequestContext.BaseUri }
}

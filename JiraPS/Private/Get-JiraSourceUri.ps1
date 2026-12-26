function Get-JiraSourceUri {
    <#
    .SYNOPSIS
        Return the site address to record on objects that have no URL of their own.

    .DESCRIPTION
        A Cloud gateway connection records its site, so a direct connection to the same site accepts the object.
        A Data Center connection records its endpoint, because the site address is only what Jira reports: a copy of a production Jira often still reports the address of production.
    #>
    [CmdletBinding()]
    [OutputType( [Uri] )]
    param(
        [Parameter( Mandatory )]
        [AtlassianPS.JiraPS.Connection]
        $RequestContext
    )

    if ($RequestContext.CloudId -and $RequestContext.SiteUri) { $RequestContext.SiteUri } else { $RequestContext.BaseUri }
}

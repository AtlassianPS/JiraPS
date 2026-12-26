function Get-JiraConnectionAddress {
    <#
    .SYNOPSIS
        Return the addresses at which links and objects belong to a connection.

    .DESCRIPTION
        These are the endpoint, the site address from Jira's responses, and the address the user connected to, such as a Cloud custom domain.
        If the address the user connected to redirected site discovery, the address that answered takes its place.
        The redirecting address can belong to another Jira installation, so its links are not trusted.
    #>
    [CmdletBinding()]
    [OutputType( [Uri] )]
    param(
        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $RequestContext
    )

    $RequestContext.BaseUri
    if ($RequestContext.SiteUri) { $RequestContext.SiteUri }
    # Confirm-JiraCandidate adds DiscoveredUri only after a redirect.
    if ($RequestContext.DiscoveredUri) { $RequestContext.DiscoveredUri } else { $RequestContext.Uri }
}

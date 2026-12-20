function Confirm-JiraObjectOrigin {
    <#
    .SYNOPSIS
        Reject an object that was read from a Jira site other than the selected connection.

    .DESCRIPTION
        Commands that change or download an item by its ID or name call this first.
        Otherwise an object read through one connection could change an unrelated item with the same ID or name on another site.
        Objects without a resource URL carry the site they were read from in SourceUri.
        A bare identifier belongs to the selected connection and passes.
        Only the site is compared, so two accounts on the same site can share objects.

    .EXAMPLE
        Confirm-JiraObjectOrigin -InputObject $version -RequestContext $RequestContext

        Throws when $version.RestUrl does not belong to the selected connection.
    #>
    [CmdletBinding()]
    param(
        [Parameter( Mandatory )]
        [Object]
        $InputObject,

        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $RequestContext
    )

    foreach ($uri in @($InputObject.RestUrl, $InputObject.Self, $InputObject.SourceUri)) {
        if (-not $uri) { continue }
        # A site root has no resource path. A gateway can also identify its site by the direct URL.
        if ([Uri]$uri -eq $RequestContext.SiteUri -or [Uri]$uri -eq $RequestContext.BaseUri) { continue }
        $resource = Resolve-JiraResourceUri -Uri $uri -RequestContext $RequestContext
        # Two Jira installations can share a host, with one at / and another at /jira.
        $prefix = $RequestContext.BaseUri.AbsolutePath.TrimEnd('/') + '/rest/'
        if (-not $resource.AbsolutePath.StartsWith($prefix, [StringComparison]::Ordinal)) {
            throw 'Jira resource URI does not belong to the selected connection endpoint.'
        }
    }
}

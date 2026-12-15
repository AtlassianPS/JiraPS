function Confirm-JiraObjectOrigin {
    <#
    .SYNOPSIS
        Reject an object that was read from a Jira site other than the selected connection.

    .DESCRIPTION
        Commands that change or download an item by its ID or name call this first.
        Otherwise an object read through one connection could change an unrelated item with the same ID or name on another site.
        An object without its own URL, such as a bare ID or name, belongs to the selected connection and passes.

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

    foreach ($uri in @($InputObject.RestUrl, $InputObject.Self)) {
        if ($uri) { $null = Resolve-JiraResourceUri -Uri $uri -RequestContext $RequestContext }
    }
}

function Resolve-JiraFixVersionPayload {
    <#
    .SYNOPSIS
        Validate version origins and emit Jira issue field references.
    #>
    [CmdletBinding()]
    [OutputType([Hashtable])]
    param(
        [Parameter( Mandatory )]
        [AllowEmptyCollection()]
        [AtlassianPS.JiraPS.Version[]]
        $Version,

        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $RequestContext
    )

    foreach ($item in $Version) {
        Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext
        if ($item.Id) { @{ id = $item.Id } }
        else { @{ name = $item.Name } }
    }
}

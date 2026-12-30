function Assert-JiraVersionTarget {
    <#
    .SYNOPSIS
        Check the IDs and origins of versions before updating or deleting them.
    #>
    [CmdletBinding()]
    param(
        [Parameter( Mandatory )]
        [AtlassianPS.JiraPS.Version[]]
        $Version,

        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $RequestContext
    )

    foreach ($item in $Version) {
        if (-not $item.Id) {
            $message = 'A version ID is required. Pass a version ID or an object returned by Get-JiraVersion.'
            throw [System.Management.Automation.ErrorRecord]::new(
                [ArgumentException]::new($message), 'ParameterValue.VersionIdRequired', 'InvalidArgument', $item
            )
        }
        Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext
    }
}

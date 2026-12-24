function Resolve-JiraIssueObject {
    <#
    .SYNOPSIS
        Use a complete typed issue or retrieve its exact key or numeric ID.
    #>
    [CmdletBinding()]
    [OutputType( [AtlassianPS.JiraPS.Issue] )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [AtlassianPS.JiraPS.Issue]
        $InputObject,

        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $RequestContext
    )

    process {
        if ($InputObject.RestURL) {
            # The caller uses this issue without another request, so it must come from the selected site.
            Confirm-JiraObjectOrigin -InputObject $InputObject -RequestContext $RequestContext
            AtlassianPS.Configuration\Write-AtlassianDebugMessage "Using `$InputObject as object" -Cmdlet $PSCmdlet
            return $InputObject
        }

        AtlassianPS.Configuration\Write-AtlassianDebugMessage "Resolve Issue '$($InputObject.Key)' to object" -Cmdlet $PSCmdlet
        Get-JiraIssue -Issue $InputObject -Connection $RequestContext -ErrorAction Stop
    }
}

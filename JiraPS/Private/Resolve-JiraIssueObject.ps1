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
            return $InputObject
        }

        Write-AtlassianDebugMessage "Fetching issue [$(Get-JiraIdentifier $InputObject)], because the input has no URL"
        Get-JiraIssue -Issue $InputObject -Connection $RequestContext -ErrorAction Stop
    }
}

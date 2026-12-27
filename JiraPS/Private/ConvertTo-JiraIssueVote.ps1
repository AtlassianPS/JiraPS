function ConvertTo-JiraIssueVote {
    <#
    .SYNOPSIS
        Convert Jira response data to AtlassianPS.JiraPS.IssueVotes objects.
    #>
    [CmdletBinding()]
    [OutputType([AtlassianPS.JiraPS.IssueVotes])]
    param(
        [Parameter( ValueFromPipeline )]
        [PSObject[]]
        $InputObject
    )

    process {
        foreach ($i in $InputObject) {
            if ($null -eq $i) { continue }
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Converting `$InputObject to AtlassianPS.JiraPS.IssueVotes"

            [AtlassianPS.JiraPS.IssueVotes]@{
                Self     = [uri]$i.self
                Votes    = ConvertTo-JiraNullableInt64 $i.votes
                HasVoted = $i.hasVoted
                Voters   = [AtlassianPS.JiraPS.User[]]@(ConvertTo-JiraUser $i.voters)
            }
        }
    }
}

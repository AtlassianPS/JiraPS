function ConvertTo-JiraIssueLink {
    <#
    .SYNOPSIS
        Convert Jira response data to AtlassianPS.JiraPS.IssueLink objects.
    #>
    [CmdletBinding()]
    [OutputType([AtlassianPS.JiraPS.IssueLink])]
    param(
        [Parameter( ValueFromPipeline )]
        [PSObject[]]
        $InputObject,

        [Uri]
        $SourceUri
    )

    process {
        foreach ($i in $InputObject) {
            if ($null -eq $i) { continue }
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Converting `$InputObject to AtlassianPS.JiraPS.IssueLink"

            $props = @{
                'Id'        = ConvertTo-JiraNullableInt64 $i.id
                'SourceUri' = if ($i.self) { [Uri]$i.self } else { $SourceUri }
            }

            if ($i.type) { $props.Type = ConvertTo-JiraIssueLinkType $i.type }

            if ($i.inwardIssue) { $props['InwardIssue'] = ConvertTo-JiraIssue $i.inwardIssue }

            if ($i.outwardIssue) { $props['OutwardIssue'] = ConvertTo-JiraIssue $i.outwardIssue }

            [AtlassianPS.JiraPS.IssueLink]$props
        }
    }
}

function ConvertTo-JiraField {
    <#
    .SYNOPSIS
        Convert Jira response data to AtlassianPS.JiraPS.Field objects.
    #>
    [CmdletBinding()]
    [OutputType([AtlassianPS.JiraPS.Field])]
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
            Write-DebugMessage "Converting `$InputObject to AtlassianPS.JiraPS.Field"

            $props = @{
                'SourceUri'   = $SourceUri
                'ID'          = $i.id
                'Name'        = $i.name
                'Custom'      = [System.Convert]::ToBoolean($i.custom)
                'Orderable'   = [System.Convert]::ToBoolean($i.orderable)
                'Navigable'   = [System.Convert]::ToBoolean($i.navigable)
                'Searchable'  = [System.Convert]::ToBoolean($i.searchable)
                'ClauseNames' = [string[]]$i.clauseNames
                'Schema'      = if ($null -ne $i.schema) { ConvertTo-JiraFieldSchema -InputObject $i.schema } else { $null }
            }

            [AtlassianPS.JiraPS.Field]$props
        }
    }
}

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

        # Jira returns fields without a self URL, and custom field IDs such as customfield_10010 differ between sites.
        # Confirm-JiraObjectOrigin reads this to stop a field from one site being looked up or set on another.
        [Uri]
        $SourceUri
    )

    process {
        foreach ($i in $InputObject) {
            if ($null -eq $i) { continue }
            AtlassianPS.Configuration\Write-AtlassianDebugMessage "Converting `$InputObject to AtlassianPS.JiraPS.Field" -Cmdlet $PSCmdlet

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

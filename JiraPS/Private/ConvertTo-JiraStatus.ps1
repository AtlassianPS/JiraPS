function ConvertTo-JiraStatus {
    <#
    .SYNOPSIS
        Convert Jira response data to AtlassianPS.JiraPS.Status objects.
    #>
    [CmdletBinding()]
    [OutputType([AtlassianPS.JiraPS.Status])]
    param(
        [Parameter( ValueFromPipeline )]
        [PSObject[]]
        $InputObject
    )

    process {
        foreach ($i in $InputObject) {
            if ($null -eq $i) { continue }
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Converting `$InputObject to AtlassianPS.JiraPS.Status"

            $props = @{
                'ID'          = ConvertTo-JiraNullableInt64 $i.id
                'Name'        = $i.name
                'Description' = $i.description
                'IconUrl'     = [uri]$i.iconUrl
                'RestUrl'     = [uri]$i.self
            }

            if ($i.statusCategory) {
                $props.StatusCategory = [AtlassianPS.JiraPS.StatusCategory]@{
                    ID        = ConvertTo-JiraNullableInt64 $i.statusCategory.id
                    Key       = $i.statusCategory.key
                    Name      = $i.statusCategory.name
                    ColorName = $i.statusCategory.colorName
                    RestUrl   = [uri]$i.statusCategory.self
                }
            }

            [AtlassianPS.JiraPS.Status]$props
        }
    }
}

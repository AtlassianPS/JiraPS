function ConvertTo-JiraGroup {
    <#
    .SYNOPSIS
        Convert Jira response data to AtlassianPS.JiraPS.Group objects.
    #>
    [CmdletBinding()]
    [OutputType([AtlassianPS.JiraPS.Group])]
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
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Converting `$InputObject to AtlassianPS.JiraPS.Group"

            $hash = @{
                Name      = $i.name
                Id        = if ($i.groupId) { $i.groupId } elseif ($i.id) { $i.id } else { $null }
                RestUrl   = [uri]$i.self
                SourceUri = $SourceUri
            }

            if ($i.users) {
                if ($null -ne $i.users.size) {
                    $size = 0
                    if ([int]::TryParse([string]$i.users.size, [ref]$size)) { $hash.Size = $size }
                }

                if ($null -ne $i.users.items) {
                    $allUsers = [System.Collections.Generic.List[AtlassianPS.JiraPS.User]]::new()
                    $i.users.items.ForEach({ $allUsers.Add((ConvertTo-JiraUser -InputObject $_)) })
                    $hash.Member = $allUsers.ToArray()
                }
            }

            [AtlassianPS.JiraPS.Group]$hash
        }
    }
}

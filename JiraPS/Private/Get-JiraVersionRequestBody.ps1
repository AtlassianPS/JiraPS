function Get-JiraVersionRequestBody {
    <#
    .SYNOPSIS
        Build the Jira REST payload fields for a version.
    #>
    [CmdletBinding()]
    [OutputType([Hashtable])]
    param(
        [Parameter( Mandatory )]
        [System.Collections.IDictionary]
        $Fields
    )

    $requestBody = @{}
    foreach ($field in @('name', 'description', 'archived', 'released')) {
        if ($Fields.Keys -contains $field) { $requestBody[$field] = $Fields[$field] }
    }
    foreach ($field in @('releaseDate', 'startDate')) {
        if ($Fields.Keys -contains $field) {
            $requestBody[$field] = $Fields[$field].ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        }
    }
    $requestBody
}

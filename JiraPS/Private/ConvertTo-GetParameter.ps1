function ConvertTo-GetParameter {
    <#
    .SYNOPSIS
        Generate the GET parameter string for a URL from a hashtable.

    .DESCRIPTION
        Both keys and values are URL-encoded so that values containing reserved
        characters (space, '&', '=', '?', '#', '+', '%', non-ASCII, ...)
        round-trip safely through Jira's REST API. Callers should pass raw
        values; do NOT pre-encode them at the call site.
        An array value repeats its key once per element.
    #>
    [CmdletBinding()]
    [OutputType( [string] )]
    param (
        [Parameter( Position = 0, Mandatory = $true, ValueFromPipeline = $true )]
        [hashtable]
        $InputObject
    )

    process {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Making HTTP get parameter string out of a hashtable"
        if ($InputObject.Count -eq 0) { return '' }

        # A parameter named Keys shadows the dictionary property.
        $pairs = foreach ($key in $InputObject.PSBase.Keys) {
            $encodedKey = ConvertTo-URLEncoded "$key"
            # An array, such as expand from ?expand=a&expand=b, repeats the key; @($null) still emits one empty value.
            foreach ($value in @($InputObject[$key])) {
                if ($null -eq $value -or "$value" -eq '') { "$encodedKey=" }
                else { "{0}={1}" -f $encodedKey, (ConvertTo-URLEncoded "$value") }
            }
        }

        # An empty array emits no pair.
        if (-not $pairs) { return '' }
        "?" + ($pairs -join "&")
    }
}

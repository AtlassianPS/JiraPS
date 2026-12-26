function Protect-JiraUserContent {
    <#
    .SYNOPSIS
        Returns a copy of bound parameters with Jira user content redacted for diagnostic traces.
    .DESCRIPTION
        Write-DebugMessage redacts credentials, headers and bodies, but keeps other strings.
        Comments, descriptions and rich text are user content, so the caller names them for redaction.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param(
        [Parameter( Mandatory )]
        [System.Collections.IDictionary]
        $BoundParameters,

        [Parameter( Mandatory )]
        [String[]]
        $Name
    )

    $parameters = [Ordered]@{}
    foreach ($key in $BoundParameters.Keys) {
        $parameters[$key] = if ($key -in $Name) { '[REDACTED]' } else { $BoundParameters[$key] }
    }
    $parameters
}

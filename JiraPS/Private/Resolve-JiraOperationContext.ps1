function Resolve-JiraOperationContext {
    <#
    .SYNOPSIS
        Resolve the Jira connection of a command: the one passed with -Connection, or the default.

    .DESCRIPTION
        Only an omitted -Connection means the default.
        An explicit $null, such as the result of a lookup that found nothing, is an error.

    .EXAMPLE
        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        Returns the connection the calling command should use.
    #>
    [CmdletBinding()]
    [OutputType( [AtlassianPS.Connection] )]
    param(
        [Parameter( Mandatory )]
        [System.Collections.IDictionary]
        $BoundParameters,

        [System.Management.Automation.PSCmdlet]
        $Cmdlet = $((Get-Variable -Scope 1 PSCmdlet).Value)
    )

    if ($BoundParameters.Keys -contains 'Connection' -and $null -eq $BoundParameters['Connection']) {
        ThrowError -ExceptionType 'System.ArgumentException' `
            -Message 'Connection is null. Pass a connection from Get-JiraConnection, or omit -Connection to use the default.' `
            -ErrorId 'JiraConnection.Null' `
            -Category InvalidArgument `
            -Cmdlet $Cmdlet
    }

    Invoke-JiraConnectionRegistry -Method Resolve -ArgumentList @(, $BoundParameters['Connection']) -Cmdlet $Cmdlet
}

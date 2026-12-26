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
    [OutputType( [AtlassianPS.JiraPS.Connection] )]
    param(
        [Parameter( Mandatory )]
        [System.Collections.IDictionary]
        $BoundParameters,

        [System.Management.Automation.PSCmdlet]
        $Cmdlet = $((Get-Variable -Scope 1 PSCmdlet).Value)
    )

    # PowerShell drops failed default parameter transformations with a warning.
    # Resolve names here so a stale default cannot redirect a command to another site.
    $connection = $BoundParameters['Connection']
    if ($connection -is [String]) {
        return Get-JiraConnection -Name $connection -ErrorAction Stop
    }

    if ($BoundParameters.Keys -contains 'Connection' -and $null -eq $connection) {
        ThrowError -ExceptionType 'System.ArgumentException' `
            -Message 'Connection is null. Pass a connection or its name, or omit -Connection to use the default.' `
            -ErrorId 'JiraConnection.Null' `
            -Category InvalidArgument `
            -Cmdlet $Cmdlet
    }

    if ($null -ne $connection -and $connection -isnot [AtlassianPS.JiraPS.Connection]) {
        ThrowError -ExceptionType 'System.ArgumentException' `
            -Message 'Pass a Jira connection or its name to -Connection.' `
            -ErrorId 'JiraConnection.Invalid' `
            -Category InvalidArgument `
            -Cmdlet $Cmdlet
    }

    Invoke-JiraConnectionRegistry -Method Resolve -ArgumentList @(, $connection) -Cmdlet $Cmdlet
}

function Select-JiraConnection {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = 'Name' )]
    [OutputType( [AtlassianPS.JiraPS.Connection] )]
    param(
        [Parameter( Mandatory, Position = 0, ParameterSetName = 'Name' )]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [String]
        $Name,

        [Parameter( Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = 'Connection' )]
        [AllowNull()] # Resolve-JiraOperationContext rejects null.
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    process {
        # Get-JiraConnection reports a missing name.
        $target = if ($PSCmdlet.ParameterSetName -eq 'Name') { Get-JiraConnection -Name $Name }
        else { Resolve-JiraOperationContext -BoundParameters $PSBoundParameters }
        if (-not $target) { return }

        Invoke-JiraConnectionRegistry -Method Select -ArgumentList $target
        $target
    }
}

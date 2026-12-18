function Select-JiraConnection {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = 'Name' )]
    [OutputType( [AtlassianPS.Connection] )]
    param(
        [Parameter( Mandatory, Position = 0, ParameterSetName = 'Name' )]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [String]
        $Name,

        [Parameter( Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = 'Connection' )]
        [AtlassianPS.Connection]
        $Connection
    )

    process {
        if ($PSCmdlet.ParameterSetName -eq 'Name') {
            # Get-JiraConnection reports a missing name.
            $Connection = Get-JiraConnection -Name $Name
            if (-not $Connection) { return }
        }

        Invoke-JiraConnectionRegistry -Method Select -ArgumentList $Connection
        $Connection
    }
}

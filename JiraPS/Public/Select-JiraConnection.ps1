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
        [AllowNull()] # Resolve-JiraOperationContext rejects null.
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        # Get-JiraConnection reports a missing name.
        $target = if ($PSCmdlet.ParameterSetName -eq 'Name') { Get-JiraConnection -Name $Name }
        else { Resolve-JiraOperationContext -BoundParameters $PSBoundParameters }
        if (-not $target) { return }

        Write-AtlassianVerboseMessage "Processing [$target]"

        Invoke-JiraConnectionRegistry -Method Select -ArgumentList $target
        $target
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

function Disconnect-Jira {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, DefaultParameterSetName = 'Name' )]
    param(
        [Parameter( Position = 0, ParameterSetName = 'Name' )]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [String]
        $Name,

        [Parameter( Mandatory, Position = 0, ValueFromPipeline, ParameterSetName = 'Connection' )]
        [AllowNull()] # Without it, PowerShell drops a null default value and the command targets the default connection.
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection,

        [Parameter( Mandatory, ParameterSetName = 'All' )]
        [Switch]
        $All
    )

    # Every branch acts in process, so an empty upstream pipeline disconnects nothing.
    process {
        if ($PSCmdlet.ParameterSetName -eq 'All' -and -not $All) { throw 'All must be enabled explicitly.' }

        $targets = switch ($PSCmdlet.ParameterSetName) {
            'Connection' { Resolve-JiraOperationContext -BoundParameters $PSBoundParameters }
            'All' { Invoke-JiraConnectionRegistry -Method List }
            default {
                # Get-JiraConnection reports a missing name.
                if ($Name) { Get-JiraConnection -Name $Name }
                else { Get-JiraConnection -Default }
            }
        }

        foreach ($target in $targets) {
            if ($PSCmdlet.ShouldProcess($target.ToString(), 'Disconnect Jira')) {
                Invoke-JiraConnectionRegistry -Method Disconnect -ArgumentList $target
                if ($script:JiraCache) {
                    foreach ($key in @($script:JiraCache.Keys | Where-Object { $_ -like "$($target.InstanceId):*" })) {
                        $script:JiraCache.Remove($key)
                    }
                }
            }
        }
    }
}

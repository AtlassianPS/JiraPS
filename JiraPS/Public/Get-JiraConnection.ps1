function Get-JiraConnection {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = 'All' )]
    [OutputType( [AtlassianPS.Connection] )]
    param(
        [Parameter( Mandatory, Position = 0, ParameterSetName = 'Name' )]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [String]
        $Name,

        [Parameter( Mandatory, ParameterSetName = 'Default' )]
        [Switch]
        $Default
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"
    }

    end {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        switch ($PSCmdlet.ParameterSetName) {
            'Name' {
                $connection = Invoke-JiraConnectionRegistry -Method Find -ArgumentList $Name
                if ($connection) { $connection }
                else {
                    WriteError -ExceptionType 'System.Management.Automation.ItemNotFoundException' `
                        -Message "No Jira connection is named '$Name'." `
                        -ErrorId 'JiraConnection.NotFound' `
                        -Category ObjectNotFound `
                        -TargetObject $Name `
                        -Cmdlet $PSCmdlet
                }
            }
            'Default' {
                if ($Default) { (AtlassianPS.Configuration\Get-AtlassianConnectionRegistry -Product Jira).Default }
            }
            default { Invoke-JiraConnectionRegistry -Method List }
        }

        Write-AtlassianVerboseMessage "Complete"
    }
}

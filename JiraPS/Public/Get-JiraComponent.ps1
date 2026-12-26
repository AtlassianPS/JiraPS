function Get-JiraComponent {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = 'ByID' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = 'ByProject' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.ProjectTransformation()]
        [AtlassianPS.JiraPS.Project[]]
        $Project,

        [Parameter( Position = 0, Mandatory, ParameterSetName = 'ByID' )]
        [Alias("Id")]
        [Int[]]
        $ComponentId,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2{0}"
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        switch ($PSCmdlet.ParameterSetName) {
            "ByProject" {
                foreach ($_project in $Project) {
                    Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$_project]"
                    Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$_project [$_project]"
                    Confirm-JiraObjectOrigin -InputObject $_project -RequestContext $RequestContext

                    # The /project/{projectIdOrKey}/components endpoint accepts
                    # either a project key or a numeric ID, so we forward whichever
                    # the typed parameter has populated.
                    $projectIdent = if ($_project.Key) { $_project.Key } else { $_project.ID }

                    $parameter = @{
                        URI    = $resourceURi -f "/project/$projectIdent/components"
                        Method = "GET"
                    }
                    Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraComponent -InputObject $result)
                }
            }
            "ByID" {
                foreach ($_id in $ComponentId) {
                    Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$_id]"
                    Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$_id [$_id]"

                    $parameter = @{
                        URI    = $resourceURi -f "/component/$_id"
                        Method = "GET"
                    }
                    Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraComponent -InputObject $result)
                }
            }
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

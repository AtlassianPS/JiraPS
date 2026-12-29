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
        Write-AtlassianVerboseMessage "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2{0}"
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        switch ($PSCmdlet.ParameterSetName) {
            "ByProject" {
                foreach ($_project in $Project) {
                    # The /project/{projectIdOrKey}/components endpoint accepts
                    # either a project key or a numeric ID, so we forward whichever
                    # the typed parameter has populated.
                    $projectIdent = if ($_project.Key) { $_project.Key } else { $_project.ID }
                    Write-AtlassianVerboseMessage "Processing [$projectIdent]"
                    Confirm-JiraObjectOrigin -InputObject $_project -RequestContext $RequestContext

                    $parameter = @{
                        URI    = $resourceURi -f "/project/$projectIdent/components"
                        Method = "GET"
                    }
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraComponent -InputObject $result)
                }
            }
            "ByID" {
                foreach ($_id in $ComponentId) {
                    Write-AtlassianVerboseMessage "Processing [$_id]"

                    $parameter = @{
                        URI    = $resourceURi -f "/component/$_id"
                        Method = "GET"
                    }
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraComponent -InputObject $result)
                }
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

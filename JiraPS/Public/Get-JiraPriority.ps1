function Get-JiraPriority {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = '_All' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = '_Search' )]
        [Int[]]
        $Id,

        [Parameter()]
        [Switch]
        $Refresh,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceUri = "/rest/api/2/priority"
        $parameter = @{
            URI         = $resourceUri
            Method      = "GET"
            CacheKey    = 'Priorities'
            CacheExpiry = [TimeSpan]::FromHours(1)
            BypassCache = $Refresh
        }
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        switch ($PSCmdlet.ParameterSetName) {
            '_All' {
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                Write-Output (ConvertTo-JiraPriority -InputObject $result)
            }
            '_Search' {
                foreach ($_id in $Id) {
                    AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_id]"

                    $parameter.URI = "$resourceUri/$_id"
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraPriority -InputObject $result)
                }
            }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

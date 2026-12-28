function Get-JiraStatus {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = '_All' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = '_Search' )]
        [Alias('IdOrName')]
        [AtlassianPS.JiraPS.StatusTransformation()]
        [AtlassianPS.JiraPS.Status[]]
        $Status,

        [Parameter()]
        [Switch]
        $Refresh,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceUri = "/rest/api/latest/status"
        $parameter = @{
            URI         = $resourceUri
            Method      = "GET"
            CacheKey    = 'Statuses'
            CacheExpiry = [TimeSpan]::FromHours(1)
            BypassCache = $Refresh
        }
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        switch ($PSCmdlet.ParameterSetName) {
            '_All' {
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                Write-Output (ConvertTo-JiraStatus -InputObject $result)
            }
            '_Search' {
                foreach ($_status in $Status) {
                    $statusIdentifier = if ($null -ne $_status.Id) { [String] $_status.Id }
                    else { $_status.Name }
                    Write-AtlassianVerboseMessage "Processing [$statusIdentifier]"
                    Confirm-JiraObjectOrigin -InputObject $_status -RequestContext $RequestContext

                    $encodedIdentifier = ConvertTo-URLEncoded -InputString $statusIdentifier

                    $parameter.URI = "$resourceUri/$encodedIdentifier"
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraStatus -InputObject $result)
                }
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

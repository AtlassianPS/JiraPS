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
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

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
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        switch ($PSCmdlet.ParameterSetName) {
            '_All' {
                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                Write-Output (ConvertTo-JiraStatus -InputObject $result)
            }
            '_Search' {
                foreach ($_status in $Status) {
                    AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_status]"
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_status [$_status]"
                    Confirm-JiraObjectOrigin -InputObject $_status -RequestContext $RequestContext

                    $statusIdentifier = if ($null -ne $_status.Id) { [String] $_status.Id }
                    else { $_status.Name }
                    $encodedIdentifier = ConvertTo-URLEncoded -InputString $statusIdentifier

                    $parameter.URI = "$resourceUri/$encodedIdentifier"
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraStatus -InputObject $result)
                }
            }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

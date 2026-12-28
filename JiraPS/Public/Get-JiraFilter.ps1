function Get-JiraFilter {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = 'ByFilter' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = 'ByFilter' )]
        [ValidateNotNull()]
        [Alias('Id')]
        [AtlassianPS.JiraPS.FilterTransformation()]
        [AtlassianPS.JiraPS.Filter[]]
        $Filter,

        [Parameter( Mandatory, ParameterSetName = 'MyFavorite' )]
        [Alias('Favourite')]
        [Switch]
        $Favorite,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/filter/{0}"
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        switch ($PSCmdlet.ParameterSetName) {
            "ByFilter" {
                foreach ($filter in $Filter) {
                    Write-AtlassianVerboseMessage "Processing [$($filter.Id)]"
                    Confirm-JiraObjectOrigin -InputObject $filter -RequestContext $RequestContext

                    $parameter = @{
                        URI    = $resourceURi -f $filter.Id
                        Method = "GET"
                    }
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraFilter -InputObject $result)
                }
            }
            "MyFavorite" {
                $parameter = @{
                    URI    = $resourceURi -f "favourite"
                    Method = "GET"
                }
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                Write-Output (ConvertTo-JiraFilter -InputObject $result)
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

function Get-JiraFilterPermission {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline )]
        [ValidateNotNullOrEmpty()]
        [Alias('Id')]
        [AtlassianPS.JiraPS.FilterTransformation()]
        [AtlassianPS.JiraPS.Filter[]]
        $Filter,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "{0}/permission"
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        $filters = foreach ($item in $Filter) {
            Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext
            if ($item.RestUrl) { $item }
            else {
                Get-JiraFilter -Id $item.Id -Connection $RequestContext -ErrorAction Stop
            }
        }

        foreach ($_filter in $filters) {
            Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $_filter)]"

            $parameter = @{
                URI    = $resourceURi -f $_filter.RestURL
                Method = "GET"
            }
            $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

            ConvertTo-JiraFilterPermission -InputObject $result -SourceUri (Get-JiraSourceUri -RequestContext $RequestContext)
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

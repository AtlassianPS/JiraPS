function Remove-JiraFilter {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( ConfirmImpact = 'Medium', SupportsShouldProcess )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline )]
        [ValidateNotNullOrEmpty()]
        [Alias('Id', 'FilterId')]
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

        foreach ($filter in $filters) {
            Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $filter)]"

            $parameter = @{
                URI    = $filter.RestURL
                Method = 'DELETE'
            }
            if ($PSCmdlet.ShouldProcess("$($filter.Name) on connection '$($RequestContext.Name)'", "Deleting Filter")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

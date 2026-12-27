function Get-JiraField {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = '_All' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = '_Search' )]
        [AtlassianPS.JiraPS.FieldTransformation()]
        [AtlassianPS.JiraPS.Field[]]
        $Field,

        [Parameter()]
        [switch]
        $Refresh,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/field"
        $allFields = $null
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        foreach ($_field in $Field) { Confirm-JiraObjectOrigin -InputObject $_field -RequestContext $RequestContext }

        if ($null -eq $allFields) {
            $parameter = @{
                URI         = $resourceURi
                Method      = "GET"
                CacheKey    = 'Fields'
                CacheExpiry = [TimeSpan]::FromHours(1)
                BypassCache = $Refresh
            }
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter
            $allFields = @(ConvertTo-JiraField -InputObject $result -SourceUri (Get-JiraSourceUri -RequestContext $RequestContext))
        }

        if ($PSCmdlet.ParameterSetName -eq '_All') { Write-Output $allFields }
        else {
            foreach ($_field in $Field) {
                AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_field]"
                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_field [$_field]"

                $matchesById = @($allFields | Where-Object -FilterScript { $_field.Id -and $_.Id -eq $_field.Id })
                if ($matchesById.Count -gt 0 -or ($_field.Id -and $_field.Name)) { Write-Output $matchesById }
                else {
                    $pattern = if ($_field.Name) { $_field.Name } else { $_field.Id }
                    $allFields | Where-Object -FilterScript { $_.Name -like $pattern }
                }
            }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

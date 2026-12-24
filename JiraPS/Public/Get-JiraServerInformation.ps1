function Get-JiraServerInformation {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter()]
        [Switch]
        $Refresh,

        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/serverInfo"
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $parameter = @{
            URI         = $resourceURi
            Method      = "GET"

            CacheKey    = 'ServerInfo'
            CacheExpiry = [TimeSpan]::FromMinutes(5)
            BypassCache = $Refresh
        }
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"

        $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter
        Write-Output (ConvertTo-JiraServerInfo -InputObject $result)
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

New-Alias -Name "Get-JiraServerInfo" -Value "Get-JiraServerInformation" -ErrorAction SilentlyContinue

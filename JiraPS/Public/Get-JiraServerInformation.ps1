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
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/serverInfo"
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $parameter = @{
            URI         = $resourceURi
            Method      = "GET"

            CacheKey    = 'ServerInfo'
            CacheExpiry = [TimeSpan]::FromMinutes(5)
            BypassCache = $Refresh
        }
        Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"

        $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter
        Write-Output (ConvertTo-JiraServerInfo -InputObject $result)
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

New-Alias -Name "Get-JiraServerInfo" -Value "Get-JiraServerInformation" -ErrorAction SilentlyContinue

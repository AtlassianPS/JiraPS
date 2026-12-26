function Get-JiraIssueType {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = '_All' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = '_Search' )]
        [AtlassianPS.JiraPS.IssueTypeTransformation()]
        [AtlassianPS.JiraPS.IssueType[]]
        $IssueType,

        [Parameter()]
        [Switch]
        $Refresh,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/issuetype"
        $allIssueTypes = $null
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        foreach ($_issueType in $IssueType) { Confirm-JiraObjectOrigin -InputObject $_issueType -RequestContext $RequestContext }

        if ($null -eq $allIssueTypes) {
            $parameter = @{
                URI         = $resourceURi
                Method      = "GET"
                CacheKey    = 'IssueTypes'
                CacheExpiry = [TimeSpan]::FromHours(1)
                BypassCache = $Refresh
            }
            Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter
            $allIssueTypes = @(ConvertTo-JiraIssueType -InputObject $result)
        }

        if ($PSCmdlet.ParameterSetName -eq '_All') { Write-Output $allIssueTypes }
        else {
            foreach ($_issueType in $IssueType) {
                Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$_issueType]"
                Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$_issueType [$_issueType]"

                $allIssueTypes | Where-Object -FilterScript {
                    if ($null -ne $_issueType.Id) { $_.Id -eq $_issueType.Id }
                    else { $_.Name -like $_issueType.Name }
                }
            }
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

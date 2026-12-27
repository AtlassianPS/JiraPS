function Get-JiraIssue {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsPaging, DefaultParameterSetName = 'Issue' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName, ParameterSetName = 'Issue' )]
        [ValidateNotNull()]
        [Alias('Key', 'Id')]
        [AtlassianPS.JiraPS.IssueTransformation(AllowCollection = $true)]
        [AtlassianPS.JiraPS.Issue[]]
        $Issue,

        [Parameter( Mandatory, ParameterSetName = 'ByJQL' )]
        [Alias('JQL')]
        [String]
        $Query,

        [Parameter( Mandatory, ParameterSetName = 'ByFilter' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.FilterTransformation()]
        [AtlassianPS.JiraPS.Filter]
        $Filter,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [String[]]
        $Fields = "*all",

        [Parameter( ParameterSetName = 'ByJQL' )]
        [Parameter( ParameterSetName = 'ByFilter' )]
        [UInt32]
        $PageSize = $script:DefaultPageSize,

        [Parameter()]
        [Alias('GetHistory')]
        [Switch]
        $IncludeHistory,

        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext

        $searchURi = "/rest/api/2/search"
        $searchURi_v3 = "/rest/api/3/search/jql"
        $resourceURi = "/rest/api/2/issue/{0}"

        [String]$Fields = $Fields -join ","
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        switch ($PSCmdlet.ParameterSetName) {
            'Issue' {
                foreach ($item in $Issue) {
                    Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext
                    $_key = if ($item.Key) { $item.Key } else { $item.Id }
                    AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_key]"
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_key [$_key]"

                    $expandValue = if ($IncludeHistory) { "transitions,changelog" }
                    else { "transitions" }
                    $getParameter = @{ expand = $expandValue }
                    if ($Fields) { $getParameter["fields"] = $Fields }

                    $parameter = @{
                        URI          = $resourceURi -f $_key
                        Method       = "GET"
                        GetParameter = $getParameter
                    }

                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                    Write-Output (ConvertTo-JiraIssue -InputObject $result)
                }
            }
            'ByJQL' {
                $expandValue = if ($IncludeHistory) { "transitions,changelog" }
                else { "transitions" }
                $parameter = @{
                    URI          = if ($isCloud) { $searchURi_v3 } else { $searchURi }
                    Method       = "GET"
                    GetParameter = @{
                        jql           = $Query
                        validateQuery = $true
                        expand        = $expandValue
                        maxResults    = $PageSize
                    }
                    OutputType   = "JiraIssue"
                    Paging       = $true
                }
                if ($Fields) { $parameter["GetParameter"]["fields"] = $Fields }
                # Paging
                ($PSCmdlet.PagingParameters | Get-Member -MemberType Property).Name | ForEach-Object {
                    $parameter[$_] = $PSCmdlet.PagingParameters.$_
                }

                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                Invoke-JiraRequest -RequestContext $RequestContext @parameter
            }
            'ByFilter' {
                Confirm-JiraObjectOrigin -InputObject $Filter -RequestContext $RequestContext
                $filterObj = (Get-JiraFilter -Id $Filter.ID -Connection $RequestContext -ErrorAction Stop).SearchUrl
                $expandValue = if ($IncludeHistory) { "transitions,changelog" }
                else { "transitions" }
                $parameter = @{
                    URI          = $filterObj
                    Method       = "GET"
                    GetParameter = @{
                        validateQuery = $true
                        expand        = $expandValue
                        maxResults    = $PageSize
                    }
                    OutputType   = "JiraIssue"
                    Paging       = $true
                }
                if ($Fields) { $parameter["GetParameter"]["fields"] = $Fields }
                # Paging
                ($PSCmdlet.PagingParameters | Get-Member -MemberType Property).Name | ForEach-Object {
                    $parameter[$_] = $PSCmdlet.PagingParameters.$_
                }

                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                Invoke-JiraRequest -RequestContext $RequestContext @parameter
            }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

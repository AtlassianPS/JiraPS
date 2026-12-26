function Get-JiraIssueWorklog {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding(SupportsPaging)]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [ValidateRange(1, [int]::MaxValue)]
        [Int]
        $PageSize = $script:DefaultPageSize,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        # Find the proper object for the Issue
        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext

        $parameter = @{
            URI               = "{0}/worklog" -f $issueObj.RestURL
            Method            = "GET"
            GetParameter      = @{
                maxResults = $PageSize
            }
            OutputType        = "JiraWorklogItem"
            Paging            = $true
            PageSize          = $PageSize
            First             = $PSCmdlet.PagingParameters.First
            Skip              = $PSCmdlet.PagingParameters.Skip
            IncludeTotalCount = $PSCmdlet.PagingParameters.IncludeTotalCount
        }

        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
        Invoke-JiraRequest -RequestContext $RequestContext @parameter
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

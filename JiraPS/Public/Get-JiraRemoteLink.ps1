function Get-JiraRemoteLink {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [Int]
        $LinkId,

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

        # Find the proper object for the Issue
        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext
        Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $issueObj)]"

        $urlAppendix = if ($LinkId) { "/$LinkId" } else { "" }

        $parameter = @{
            URI    = "{0}/remotelink{1}" -f $issueObj.RestUrl, $urlAppendix
            Method = "GET"
        }
        $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

        Write-Output (ConvertTo-JiraLink -InputObject $result)
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

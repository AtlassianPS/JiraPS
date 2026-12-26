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
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$Issue]"
        Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$Issue [$Issue]"

        # Find the proper object for the Issue
        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext

        $urlAppendix = if ($LinkId) { "/$LinkId" } else { "" }

        $parameter = @{
            URI    = "{0}/remotelink{1}" -f $issueObj.RestUrl, $urlAppendix
            Method = "GET"
        }
        Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
        $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

        Write-Output (ConvertTo-JiraLink -InputObject $result)
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

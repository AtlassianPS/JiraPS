function Get-JiraIssueAttachment {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [String]
        $FileName,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        # Find the proper object for the Issue
        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext
        Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $issueObj)]"

        if ($issueObj.Attachment) {
            if ($FileName) { $attachments = $issueObj.Attachment | Where-Object { $_.Filename -like $FileName } }
            else { $attachments = $issueObj.Attachment }

            ConvertTo-JiraAttachment -InputObject $attachments
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

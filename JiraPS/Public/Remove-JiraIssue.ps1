function Remove-JiraIssue {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [ValidateNotNull()]
        [Alias('Key', 'Id')]
        [AtlassianPS.JiraPS.IssueTransformation(AllowCollection = $true)]
        [AtlassianPS.JiraPS.Issue[]]$Issue,

        [Alias('deleteSubtasks')]
        [Switch]$IncludeSubTasks,

        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]$Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        foreach ($item in $Issue) {
            $issueObject = Resolve-JiraIssueObject -InputObject $item -RequestContext $requestContext
            Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $issueObject)]"

            $action = if ($IncludeSubTasks) { 'Remove issue and sub-tasks' } else { 'Remove issue' }
            if ($PSCmdlet.ShouldProcess("$($issueObject.Key) on connection '$($requestContext.Name)'", $action)) {
                $parameters = @{
                    Uri          = $issueObject.RestUrl
                    Method       = 'Delete'
                    GetParameter = @{ deleteSubtasks = $IncludeSubTasks.ToString().ToLowerInvariant() }
                }
                $null = Invoke-JiraRequest -RequestContext $requestContext @parameters
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

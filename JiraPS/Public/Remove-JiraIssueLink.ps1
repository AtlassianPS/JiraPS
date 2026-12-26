function Remove-JiraIssueLink {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'ByIssueLink' )]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ParameterSetName = 'ByIssueLink' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueLinkTransformation(AllowPipelineFallthrough = $true)]
        [AtlassianPS.JiraPS.IssueLink[]]
        $IssueLink,

        [Parameter( Mandatory, ValueFromPipeline, ParameterSetName = 'ByIssue' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation(AllowPipelineFallthrough = $true)]
        [AtlassianPS.JiraPS.Issue[]]
        $Issue,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/issueLink/{0}"
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $linksToRemove = switch ($PSCmdlet.ParameterSetName) {
            'ByIssue' {
                foreach ($currentIssue in $Issue) {
                    $resolvedIssue = if ($currentIssue.IssueLinks) {
                        Confirm-JiraObjectOrigin -InputObject $currentIssue -RequestContext $RequestContext
                        $currentIssue
                    }
                    else {
                        Resolve-JiraIssueObject -InputObject $currentIssue -RequestContext $RequestContext -ErrorAction Stop
                    }

                    foreach ($link in @($resolvedIssue.IssueLinks)) {
                        if ($link) { $link }
                    }
                }
            }
            default { $IssueLink }
        }

        foreach ($link in $linksToRemove) {
            Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$link]"
            Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$link [$link]"
            Confirm-JiraObjectOrigin -InputObject $link -RequestContext $RequestContext

            $parameter = @{
                URI    = $resourceURi -f $link.id
                Method = "DELETE"
            }
            Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            if ($PSCmdlet.ShouldProcess("$($link.id) on connection '$($RequestContext.Name)'", "Remove IssueLink")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

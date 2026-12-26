function Add-JiraIssueWatcher {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess )]
    param(
        [Parameter( Mandatory )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.UserTransformation()]
        [AtlassianPS.JiraPS.User[]]
        $Watcher,

        [Parameter( Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext

        $resourceURi = "{0}/watchers"
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        # Find the proper object for the Issue
        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext

        foreach ($_watcher in $Watcher) {
            Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$_watcher]"
            Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$_watcher [$_watcher]"

            $user = Resolve-JiraUser -InputObject $_watcher -RequestContext $RequestContext -ErrorAction Stop
            $identifier = if ($isCloud) { $user.AccountId } else { $user.Name }
            if (-not $identifier) { throw 'Watcher requires an accountId on Cloud or a username on Data Center.' }
            $watcherBody = ConvertTo-Json -InputObject $identifier
            $parameter = @{
                URI    = $resourceURi -f $issueObj.RestURL
                Method = "POST"
                Body   = $watcherBody
            }
            Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            if ($PSCmdlet.ShouldProcess("$($issueObj.Key) on connection '$($RequestContext.Name)'", "Adding user '$_watcher' as watcher.")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

function Remove-JiraRemoteLink {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( ConfirmImpact = 'High', SupportsShouldProcess )]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [Parameter( Mandatory )]
        [AtlassianPS.JiraPS.LinkTransformation()]
        [AtlassianPS.JiraPS.Link[]]
        $Link,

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

        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$Issue]"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$Issue [$Issue]"

        # Find the proper object for the Issue
        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext

        foreach ($_link in $Link) {
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_link]"
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_link [$_link]"
            Confirm-JiraObjectOrigin -InputObject $_link -RequestContext $RequestContext

            $parameter = @{
                URI    = "{0}/remotelink/{1}" -f $issueObj.RestURL, $_link.Id
                Method = "DELETE"
            }
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            if ($PSCmdlet.ShouldProcess("$($issueObj.Key) on connection '$($RequestContext.Name)'", "Remove RemoteLink '$_link'")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

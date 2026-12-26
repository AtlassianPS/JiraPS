function Get-JiraIssueLink {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [Alias('Id')]
        [AtlassianPS.JiraPS.IssueLinkTransformation()]
        [AtlassianPS.JiraPS.IssueLink[]]
        $IssueLink,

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

        foreach ($link in $IssueLink) {
            if ($null -eq $link.Id -or $link.Id -le 0) { throw 'IssueLink requires a positive issue-link ID.' }
            Confirm-JiraObjectOrigin -InputObject $link -RequestContext $RequestContext
            $_id = $link.Id
            Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$_id]"
            Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$_id [$_id]"

            $parameter = @{
                URI    = $resourceURi -f $_id
                Method = "GET"
            }
            Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

            Write-Output (ConvertTo-JiraIssueLink -InputObject $result -SourceUri (Get-JiraSourceUri -RequestContext $RequestContext))
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

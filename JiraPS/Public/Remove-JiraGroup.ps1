function Remove-JiraGroup {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, ConfirmImpact = 'High' )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.GroupTransformation()]
        [Alias('GroupName')]
        [AtlassianPS.JiraPS.Group[]]
        $Group,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext

        $resourceUri = "/rest/api/2/group"
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        foreach ($_group in $Group) {
            Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$_group]"
            Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$_group [$_group]"
            Confirm-JiraObjectOrigin -InputObject $_group -RequestContext $RequestContext

            $getParameter = if ($isCloud -and $_group.Id) { @{ groupId = $_group.Id } }
            else { @{ groupname = $_group.Name } }

            $target = if ($_group.Name) { $_group.Name } else { $_group.Id }

            $parameter = @{
                URI          = $resourceUri
                Method       = "DELETE"
                GetParameter = $getParameter
            }
            Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            if ($PSCmdlet.ShouldProcess("$target on connection '$($RequestContext.Name)'", "Remove group")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

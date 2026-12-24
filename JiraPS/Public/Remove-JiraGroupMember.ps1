function Remove-JiraGroupMember {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, ConfirmImpact = 'High' )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.GroupTransformation()]
        [Alias('GroupName')]
        [AtlassianPS.JiraPS.Group[]]
        $Group,

        [Parameter( Mandatory )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.UserTransformation()]
        [Alias('UserName')]
        [AtlassianPS.JiraPS.User[]]
        $User,

        [Parameter()]
        [Switch]
        $PassThru,

        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext

        $resourceURi = "/rest/api/2/group/user"
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        foreach ($_group in $Group) {
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_group]"
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_group [$_group]"
            Confirm-JiraObjectOrigin -InputObject $_group -RequestContext $RequestContext

            foreach ($_user in $User) {
                AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_user]"
                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_user [$_user]"

                $userObj = Resolve-JiraUser -InputObject $_user -RequestContext $RequestContext -ErrorAction Stop
                if (($isCloud -and -not $userObj.AccountId) -or (-not $isCloud -and -not $userObj.Name)) {
                    throw 'User requires an accountId on Cloud or a username on Data Center.'
                }
                $userIdentifier = if ($isCloud -and $userObj.AccountId) { $userObj.AccountId }
                else { $userObj.Name }

                $getParameter = if ($isCloud -and $_group.Id) { @{ groupId = $_group.Id } }
                else { @{ groupname = $_group.Name } }

                if ($isCloud) { $getParameter['accountId'] = $userIdentifier }
                else { $getParameter['username'] = $userIdentifier }
                $target = if ($_group.Name) { $_group.Name } else { $_group.Id }
                $parameter = @{
                    URI          = $resourceURi
                    Method       = "DELETE"
                    GetParameter = $getParameter
                }
                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                if ($PSCmdlet.ShouldProcess("$target on connection '$($RequestContext.Name)'", "Remove $($userObj.DisplayName) from group")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
            }

            if ($PassThru) { Write-Output $_group }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

function Add-JiraGroupMember {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess )]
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
        $resolvedUsers = $null
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        foreach ($_group in $Group) {
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_group]"
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_group [$_group]"
            Confirm-JiraObjectOrigin -InputObject $_group -RequestContext $RequestContext

            $result = $null
            if ($null -eq $resolvedUsers) { $resolvedUsers = @($User | Resolve-JiraUser -RequestContext $RequestContext -ErrorAction Stop) }
            $existingMembers = @(Get-JiraGroupMember -Group $_group -Connection $RequestContext -ErrorAction Stop)

            foreach ($_user in $resolvedUsers) {
                if (($isCloud -and -not $_user.AccountId) -or (-not $isCloud -and -not $_user.Name)) {
                    throw 'User requires an accountId on Cloud or a username on Data Center.'
                }

                $userDisplayIdentifier = if ($_user.AccountId) { $_user.AccountId }
                else { $_user.Name }
                $memberExists = if ($isCloud -and $_user.AccountId) { @($existingMembers.AccountId) -contains $_user.AccountId }
                elseif ($_user.Name) { @($existingMembers.Name) -contains $_user.Name }
                else { $false }
                if (-not $memberExists) {
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "User [$userDisplayIdentifier] is not already in group [$_group]. Adding user."

                    $memberBody = if ($isCloud -and $_user.AccountId) { @{ 'accountId' = $_user.AccountId } }
                    else { @{ 'name' = $_user.Name } }
                    $getParameter = if ($isCloud -and $_group.Id) { @{ groupId = $_group.Id } }
                    else { @{ groupname = $_group.Name } }
                    $target = if ($_group.Name) { $_group.Name } else { $_group.Id }
                    $parameter = @{
                        URI          = $resourceURi
                        Method       = "POST"
                        GetParameter = $getParameter
                        Body         = ConvertTo-Json -InputObject $memberBody
                    }
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    if ($PSCmdlet.ShouldProcess("$target on connection '$($RequestContext.Name)'", "Adding user '$userDisplayIdentifier'.")) {
                        $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter
                    }
                }
                else {
                    $errorMessage = @{
                        Category = "ResourceExists"
                        ErrorId  = "Adding [$_user] to [$_group]"
                        Message  = "User [$_user] is already a member of group [$_group]"
                    }
                    WriteError @errorMessage
                }
            }

            if ($PassThru) { Write-Output (ConvertTo-JiraGroup -InputObject $result -SourceUri (Get-JiraSourceUri -RequestContext $RequestContext)) }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

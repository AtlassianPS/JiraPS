function Remove-JiraUser {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( ConfirmImpact = 'High', SupportsShouldProcess )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.UserTransformation()]
        [Alias('UserName')]
        [AtlassianPS.JiraPS.User]
        $User,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext

        $resourceURi = if ($isCloud) { "/rest/api/2/user?accountId={0}" }
        else { "/rest/api/2/user?username={0}" }
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $userObj = Resolve-JiraUser -InputObject $User -RequestContext $RequestContext -ErrorAction Stop

        $userIdentifier = if ($isCloud) { $userObj.AccountId } else { $userObj.Name }
        if (-not $userIdentifier) { throw 'User requires an accountId on Cloud or a username on Data Center.' }
        $parameter = @{
            URI    = $resourceURi -f [Uri]::EscapeDataString($userIdentifier)
            Method = "DELETE"
        }
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
        if ($PSCmdlet.ShouldProcess("$($userObj.DisplayName) ($userIdentifier) on connection '$($RequestContext.Name)'", 'Remove user')) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

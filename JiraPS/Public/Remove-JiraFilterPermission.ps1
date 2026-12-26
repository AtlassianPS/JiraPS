function Remove-JiraFilterPermission {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( ConfirmImpact = 'Medium', SupportsShouldProcess, DefaultParameterSetName = 'Permission' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [Alias('FilterId', 'Id')]
        [AtlassianPS.JiraPS.FilterTransformation()]
        [AtlassianPS.JiraPS.Filter]
        $Filter,

        [Parameter( Mandatory, Position = 1, ParameterSetName = 'Permission' )]
        [ValidateNotNullOrEmpty()]
        [Alias('PermissionId')]
        [AtlassianPS.JiraPS.FilterPermissionTransformation()]
        [AtlassianPS.JiraPS.FilterPermission[]]
        $Permission,

        [Parameter( Mandatory, ParameterSetName = 'All' )]
        [Switch]
        $All,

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

        foreach ($item in @($Filter) + $Permission) {
            if ($item) { Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext }
        }

        $filterObject = if ($Filter.RestUrl) { $Filter }
        else {
            Get-JiraFilter -Id $Filter.Id -Connection $RequestContext -ErrorAction Stop
        }

        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$filterObject]"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$filterObject [$filterObject]"

        if ($PSCmdlet.ParameterSetName -eq 'All' -and -not $All) { throw 'Supply -All to remove every filter permission.' }
        $permissions = if ($PSCmdlet.ParameterSetName -eq 'Permission') { $Permission }
        else {
            $permissionResponse = Invoke-JiraRequest -RequestContext $RequestContext -Uri "$($filterObject.RestUrl)/permission" -Method Get -ErrorAction Stop
            @(ConvertTo-JiraFilterPermission -InputObject $permissionResponse)
        }

        if (-not $permissions) {
            ThrowError -ExceptionType 'System.ArgumentException' `
                -ErrorId 'ParameterValue.FilterWithoutPermission' `
                -Category InvalidArgument `
                -TargetObject $Filter `
                -Message 'The filter has no permissions to remove.'
        }

        foreach ($permissionToRemove in $permissions) {
            if ($null -eq $permissionToRemove -or $null -eq $permissionToRemove.Id -or $permissionToRemove.Id -lt 0) {
                ThrowError -ExceptionType 'System.ArgumentException' `
                    -ErrorId 'ParameterValue.InvalidFilterPermissionId' `
                    -Category InvalidArgument `
                    -TargetObject $permissionToRemove `
                    -Message 'Permission must contain non-negative numeric permission IDs.'
            }
        }

        foreach ($permissionToRemove in $permissions) {
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing permission [$($permissionToRemove.Id)]"
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$permissionToRemove [$permissionToRemove]"

            $parameter = @{
                URI    = "{0}/permission/{1}" -f $filterObject.RestUrl, $permissionToRemove.Id
                Method = 'DELETE'
            }

            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            if ($PSCmdlet.ShouldProcess("$($filterObject.Name) on connection '$($RequestContext.Name)'", "Remove permission $($permissionToRemove.Id)")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

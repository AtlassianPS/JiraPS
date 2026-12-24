function Add-JiraFilterPermission {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline )]
        [ValidateNotNullOrEmpty()]
        [Alias('Id')]
        [AtlassianPS.JiraPS.FilterTransformation()]
        [AtlassianPS.JiraPS.Filter[]]
        $Filter,

        [Parameter( Mandatory )]
        [ValidateNotNullOrEmpty()]
        [ValidateSet('Group', 'Project', 'ProjectRole', 'Authenticated', 'Global')]
        [String]
        $Type,

        [Parameter()]
        [String]
        $Value,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "{0}/permission"
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        $filters = foreach ($item in $Filter) {
            Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext
            if ($item.RestUrl) { $item }
            else {
                Get-JiraFilter -Id $item.Id -Connection $RequestContext -ErrorAction Stop
            }
        }

        $body = @{
            type = $Type.ToLower()
        }
        switch ($Type) {
            "Group" { $body["groupname"] = $Value }
            "Project" { $body["projectId"] = $Value }
            "ProjectRole" { $body["projectRoleId"] = $Value }
            "Authenticated" { }
            "Global" { }
        }

        foreach ($_filter in $filters) {
            $parameter = @{
                URI    = $resourceURi -f $_filter.RestURL
                Method = "POST"
                Body   = ConvertTo-Json $body
            }
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
            if ($PSCmdlet.ShouldProcess("$($_filter.Name) on connection '$($RequestContext.Name)'", "Add Permission [$Type - $Value]")) {
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                ConvertTo-JiraFilterPermission -InputObject $result -SourceUri (Get-JiraSourceUri -RequestContext $RequestContext)
            }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

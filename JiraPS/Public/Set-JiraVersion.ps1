function Set-JiraVersion {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.VersionTransformation()]
        [AtlassianPS.JiraPS.Version[]]
        $Version,

        [Parameter()]
        [String]
        $Name,

        [Parameter()]
        [String]
        $Description,

        [Parameter()]
        [Bool]
        $Archived,

        [Parameter()]
        [Bool]
        $Released,

        [Parameter()]
        [DateTime]
        $ReleaseDate,

        [Parameter()]
        [DateTime]
        $StartDate,

        [Parameter()]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.ProjectTransformation()]
        [AtlassianPS.JiraPS.Project]
        $Project,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters (Protect-JiraUserContent -BoundParameters $PSBoundParameters -Name Description, Version)

        Assert-JiraVersionTarget -Version $Version -RequestContext $requestContext

        $requestBody = Get-JiraVersionRequestBody -Fields $PSBoundParameters
        if ($PSBoundParameters.ContainsKey('Project')) {
            Confirm-JiraObjectOrigin -InputObject $Project -RequestContext $requestContext

            $requestBody.projectId = if ($Project.Id) { $Project.Id }
            else {
                (Get-JiraProject -Project $Project.Key -Connection $requestContext -ErrorAction Stop).Id
            }
        }

        foreach ($item in $Version) {
            Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $item)]"

            $currentVersion = Get-JiraVersion -Id $item.Id -Connection $requestContext -ErrorAction Stop
            if ($PSCmdlet.ShouldProcess("$($currentVersion.Name) on connection '$($requestContext.Name)'", 'Update version')) {
                $parameter = @{
                    Uri    = $currentVersion.RestUrl
                    Method = 'PUT'
                    Body   = ConvertTo-Json -InputObject $requestBody
                }
                $result = Invoke-JiraRequest -RequestContext $requestContext @parameter
                ConvertTo-JiraVersion -InputObject $result
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

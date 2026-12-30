function New-JiraVersion {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, DefaultParameterSetName = 'byObject' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = 'byObject' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.VersionTransformation()]
        [AtlassianPS.JiraPS.Version]
        $InputObject,

        [Parameter( Position = 0, Mandatory, ParameterSetName = 'byParameters' )]
        [String]
        $Name,

        [Parameter( Position = 1, Mandatory, ParameterSetName = 'byParameters' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.ProjectTransformation()]
        [AtlassianPS.JiraPS.Project]
        $Project,

        [Parameter( ParameterSetName = 'byParameters' )]
        [String]
        $Description,

        [Parameter( ParameterSetName = 'byParameters' )]
        [Bool]
        $Archived,

        [Parameter( ParameterSetName = 'byParameters' )]
        [Bool]
        $Released,

        [Parameter( ParameterSetName = 'byParameters' )]
        [DateTime]
        $ReleaseDate,

        [Parameter( ParameterSetName = 'byParameters' )]
        [DateTime]
        $StartDate,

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
        Write-AtlassianDebugMessage -BoundParameters (Protect-JiraUserContent -BoundParameters $PSBoundParameters -Name Description, InputObject)

        if ($PSCmdlet.ParameterSetName -eq 'byObject') {
            Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $InputObject)]"
            Confirm-JiraObjectOrigin -InputObject $InputObject -RequestContext $requestContext

            $fields = @{
                Name        = $InputObject.Name
                Description = $InputObject.Description
                Archived    = $InputObject.Archived
                Released    = $InputObject.Released
            }
            if ($null -ne $InputObject.ReleaseDate) { $fields.ReleaseDate = $InputObject.ReleaseDate }
            if ($null -ne $InputObject.StartDate) { $fields.StartDate = $InputObject.StartDate }

            $requestBody = Get-JiraVersionRequestBody -Fields $fields
            if ($null -ne $InputObject.Project) { $requestBody.projectId = $InputObject.Project }
        }
        else {
            Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $Name)]"
            Confirm-JiraObjectOrigin -InputObject $Project -RequestContext $requestContext

            $requestBody = Get-JiraVersionRequestBody -Fields $PSBoundParameters
            if ($Project.Id) { $requestBody.projectId = $Project.Id }
            elseif ($Project.Key) { $requestBody.project = $Project.Key }
        }

        if ($PSCmdlet.ShouldProcess("$($requestBody.name) on connection '$($requestContext.Name)'", 'Create version')) {
            $parameter = @{
                Uri    = '/rest/api/2/version'
                Method = 'POST'
                Body   = ConvertTo-Json -InputObject $requestBody
            }
            $result = Invoke-JiraRequest -RequestContext $requestContext @parameter
            ConvertTo-JiraVersion -InputObject $result
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

function Get-JiraVersion {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsPaging, DefaultParameterSetName = 'Version' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = 'Version' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.VersionTransformation(AllowPipelineFallthrough = $true)]
        [Alias('Id')]
        [AtlassianPS.JiraPS.Version[]]
        $Version,

        [Parameter( Mandatory, ValueFromPipeline, ParameterSetName = 'Project' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.ProjectTransformation(AllowPipelineFallthrough = $true)]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Project[]]
        $Project,

        [Parameter( ParameterSetName = 'Project' )]
        [String[]]
        $Name = '*',

        [Parameter( ParameterSetName = 'Project' )]
        [ValidateSet('sequence', 'name', 'startDate', 'releaseDate')]
        [String]
        $Sort = 'name',

        [Parameter()]
        [ValidateRange(1, [Int32]::MaxValue)]
        [Int]
        $PageSize = $script:DefaultPageSize,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
        $matchedVersions = [System.Collections.Generic.List[Object]]::new()
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        if ($PSCmdlet.ParameterSetName -eq 'Version') {
            foreach ($item in $Version) {
                Confirm-JiraObjectOrigin -InputObject $item -RequestContext $requestContext
                if (-not $item.Id) {
                    throw [ArgumentException]::new('A version ID is required. Use -Project and -Name to look up a version by name.')
                }
                Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $item)]"

                $result = Invoke-JiraRequest -Uri "/rest/api/2/version/$($item.Id)" -Method GET -RequestContext $requestContext
                foreach ($match in (ConvertTo-JiraVersion -InputObject $result)) {
                    $matchedVersions.Add($match)
                }
            }
        }
        else {
            foreach ($item in $Project) {
                Confirm-JiraObjectOrigin -InputObject $item -RequestContext $requestContext
                Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $item)]"

                $projectIdentifier = if ($item.Key) { $item.Key } else { $item.Id }
                $resolvedProject = Get-JiraProject -Project $projectIdentifier -Connection $requestContext -ErrorAction Stop
                $parameter = @{
                    Uri          = "/rest/api/2/project/$($resolvedProject.Key)/version"
                    Method       = 'GET'
                    GetParameter = @{ orderBy = $Sort; maxResults = $PageSize }
                    Paging       = $true
                    PageSize     = $PageSize
                    OutputType   = 'JiraVersion'
                }

                foreach ($versionResult in (Invoke-JiraRequest -RequestContext $requestContext @parameter)) {
                    foreach ($pattern in $Name) {
                        if ($versionResult.Name -like $pattern) {
                            $matchedVersions.Add($versionResult)
                            break
                        }
                    }
                }
            }
        }
    }

    end {
        $paging = $PSCmdlet.PagingParameters
        if ($paging.IncludeTotalCount) { $paging.NewTotalCount($matchedVersions.Count, 1.0) }

        if ($paging.Skip -lt $matchedVersions.Count) {
            $start = [Int]$paging.Skip
            $take = [Math]::Min([UInt64]($matchedVersions.Count - $start), $paging.First)
            for ($offset = 0; $offset -lt $take; $offset++) {
                Write-Output $matchedVersions[$start + $offset]
            }
        }

        Write-AtlassianVerboseMessage "Complete"
    }
}

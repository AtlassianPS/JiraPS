function Move-JiraVersion {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, DefaultParameterSetName = 'ByAfter' )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.VersionTransformation()]
        [AtlassianPS.JiraPS.Version]
        $Version,

        [Parameter( Mandatory, ParameterSetName = 'ByPosition' )]
        [ValidateSet('First', 'Last', 'Earlier', 'Later')]
        [String]
        $Position,

        [Parameter( Mandatory, ParameterSetName = 'ByAfter' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.VersionTransformation()]
        [AtlassianPS.JiraPS.Version]
        $After,

        [Parameter()]
        [AtlassianPS.JiraPS.ConnectionTransformation()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [AtlassianPS.Connection]
        $Connection
    )

    begin {
        Write-Verbose "[$($MyInvocation.MyCommand.Name)] Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $versionResourceUri = "/rest/api/2/version/{0}/move"
    }

    process {
        Write-DebugMessage "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters

        if (-not $Version.Id) {
            $errorItem = [System.Management.Automation.ErrorRecord]::new(
                ([System.ArgumentException]"Version ID is required"),
                'ParameterValue.VersionIdRequired',
                [System.Management.Automation.ErrorCategory]::InvalidArgument,
                $Version
            )

            $errorItem.ErrorDetails = "Move-JiraVersion requires a version ID for -Version. Provide a numeric version ID or an AtlassianPS.JiraPS.Version object with an ID."
            ThrowError -ErrorRecord $errorItem
        }
        Confirm-JiraObjectOrigin -InputObject $Version -RequestContext $RequestContext
        if ($After) { Confirm-JiraObjectOrigin -InputObject $After -RequestContext $RequestContext }

        $requestBody = @{ }
        switch ($PsCmdlet.ParameterSetName) {
            'ByPosition' { $requestBody["position"] = $Position }
            'ByAfter' {
                if ($After.RestUrl) { $afterSelfUri = $After.RestUrl }
                else {
                    if (-not $After.Id) {
                        $errorItem = [System.Management.Automation.ErrorRecord]::new(
                            ([System.ArgumentException]"Version ID is required"),
                            'ParameterValue.VersionIdRequired',
                            [System.Management.Automation.ErrorCategory]::InvalidArgument,
                            $After
                        )

                        $errorItem.ErrorDetails = "Move-JiraVersion requires a version ID or RestUrl for -After. Provide a numeric version ID or an AtlassianPS.JiraPS.Version object with an ID or RestUrl."
                        ThrowError -ErrorRecord $errorItem
                    }
                    $versionObj = Get-JiraVersion -Id $After.Id -Connection $RequestContext -ErrorAction Stop
                    $afterSelfUri = $versionObj.RestUrl
                }

                $requestBody["after"] = $afterSelfUri
            }
        }

        $parameter = @{
            URI    = $versionResourceUri -f $Version.Id
            Method = "POST"
            Body   = ConvertTo-Json $requestBody
        }

        Write-DebugMessage "Invoking JiraMethod with `$parameter"
        if ($PSCmdlet.ShouldProcess($Version.Id, 'Move version')) {
            $null = Invoke-JiraRequest -RequestContext $RequestContext @parameter
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand.Name)] Complete"
    }
}

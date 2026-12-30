function Remove-JiraVersion {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, ConfirmImpact = 'High' )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.VersionTransformation()]
        [AtlassianPS.JiraPS.Version[]]
        $Version,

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
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        Assert-JiraVersionTarget -Version $Version -RequestContext $requestContext

        foreach ($item in $Version) {
            Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $item)]"

            $currentVersion = Get-JiraVersion -Id $item.Id -Connection $requestContext -ErrorAction Stop
            if ($PSCmdlet.ShouldProcess("$($currentVersion.Name) on connection '$($requestContext.Name)'", 'Remove version')) {
                $null = Invoke-JiraRequest -Uri $currentVersion.RestUrl -Method DELETE -RequestContext $requestContext
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

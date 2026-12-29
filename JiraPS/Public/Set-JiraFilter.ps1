function Set-JiraFilter {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess )]
    param(
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNullOrEmpty()]
        [AtlassianPS.JiraPS.FilterTransformation()]
        [AtlassianPS.JiraPS.Filter]
        $Filter,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [String]
        $Name,

        [Parameter()]
        [String]
        $Description,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [String]
        $JQL,

        [Parameter()]
        [Alias('Favourite')]
        [Bool]
        $Favorite,

        [Switch]
        $PassThru,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters (Protect-JiraUserContent -BoundParameters $PSBoundParameters -Name Description)

        Confirm-JiraObjectOrigin -InputObject $Filter -RequestContext $RequestContext
        if ($Filter -and -not $Filter.RestUrl) {
            $Filter = Get-JiraFilter -Id $Filter.Id -Connection $RequestContext -ErrorAction Stop
        }
        Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $Filter)]"

        $requestBody = @{}
        if ($PSCmdlet.MyInvocation.BoundParameters.ContainsKey("Name")) { $requestBody["name"] = $Name }
        if ($PSCmdlet.MyInvocation.BoundParameters.ContainsKey("Description")) { $requestBody["description"] = $Description }
        if ($PSCmdlet.MyInvocation.BoundParameters.ContainsKey("JQL")) { $requestBody["jql"] = $JQL }
        if ($PSCmdlet.MyInvocation.BoundParameters.ContainsKey("Favorite")) { $requestBody["favourite"] = $Favorite }

        if ($requestBody.Keys.Count) {
            $parameter = @{
                URI    = $Filter.RestURL
                Method = "PUT"
                Body   = ConvertTo-Json -InputObject $requestBody
            }
            if ($PSCmdlet.ShouldProcess("$($Filter.Name) on connection '$($RequestContext.Name)'", "Update Filter")) {
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                if ($PassThru) { ConvertTo-JiraFilter -InputObject $result }
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

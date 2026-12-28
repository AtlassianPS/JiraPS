function Invoke-JiraMethod {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding(SupportsPaging, SupportsShouldProcess, PositionalBinding = $false)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [Uri]
        $Uri,

        [Microsoft.PowerShell.Commands.WebRequestMethod]
        $Method = 'Get',

        [Object]
        $Body,

        [ValidateNotNullOrEmpty()]
        [String]
        $ContentType,

        [ValidateNotNull()]
        [Hashtable]
        $Headers = @{},

        [ValidateNotNull()]
        [Hashtable]
        $QueryParameter = @{},

        [Switch]
        $Paging,

        [ValidateRange(1, [int]::MaxValue)]
        [Int]
        $PageSize = $script:DefaultPageSize,

        [ValidateNotNullOrEmpty()]
        [String]
        $OutFile,

        [Switch]
        $RawResponse,

        [ValidateRange(0, [int]::MaxValue)]
        [Int]
        $TimeoutSec = 100,

        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        if (-not $Paging -and @('PageSize', 'First', 'Skip', 'IncludeTotalCount' | Where-Object { $PSBoundParameters.ContainsKey($_) }).Count) {
            throw 'PageSize, First, Skip and IncludeTotalCount require -Paging.'
        }
        if (@($Paging, $RawResponse, [bool]$OutFile | Where-Object { $_ }).Count -gt 1) {
            throw 'Choose only one response mode: Paging, RawResponse or OutFile.'
        }
        if ($Paging -and $Method -ne 'Get') { throw 'Automatic paging supports GET requests. Manage continuation explicitly for other methods.' }
        if ($PSBoundParameters.ContainsKey('PageSize') -and $QueryParameter.ContainsKey('maxResults')) {
            throw 'Supply PageSize or QueryParameter.maxResults, not both.'
        }

        if ($OutFile) {
            $provider = $null
            $drive = $null
            $OutFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile, [ref]$provider, [ref]$drive)
            if ($provider.Name -ne 'FileSystem') { throw 'OutFile must be a file-system path.' }
            if (Test-Path -LiteralPath $OutFile -PathType Container) { throw 'OutFile must name a file, not a directory.' }
        }
        $requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters
        $target = "$((Resolve-JiraResourceUri -Uri $Uri -RequestContext $requestContext).GetLeftPart('Path')) on connection '$($requestContext.Name)'"
        if ($OutFile) { $target = "$target -> $OutFile" }
        if (($Method -notin @('Get', 'Head', 'Options') -or $OutFile) -and -not $PSCmdlet.ShouldProcess($target, "$Method Jira request")) { return }

        $request = @{
            Uri            = $Uri
            Method         = $Method
            GetParameter   = $QueryParameter
            RequestContext = $requestContext
            Cmdlet         = $PSCmdlet
        }
        foreach ($key in @('Body', 'ContentType', 'Headers', 'Paging', 'PageSize', 'RawResponse', 'TimeoutSec', 'First', 'Skip', 'IncludeTotalCount')) {
            if ($PSBoundParameters.ContainsKey($key)) { $request[$key] = $PSBoundParameters[$key] }
        }
        if ($OutFile) { $request['OutFile'] = $OutFile }
        Invoke-JiraRequest @request
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

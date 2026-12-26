function New-JiraWebRequestSplat {
    <#
    .SYNOPSIS
        Build an authenticated web request and encode structured JSON or raw payloads.
    .DESCRIPTION
        Strings use UTF-8 and byte arrays are sent unchanged.
        Explicit null bodies use the JSON null literal on every supported PowerShell edition.
        File transfers retain the module's private multipart upload support.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseShouldProcessForStateChangingFunctions',
        '',
        Justification = 'Private helper used internally by Invoke-JiraRequest; it does not perform an external side-effectful action itself.'
    )]
    param(
        [Parameter( Mandatory )]
        [Uri]
        $Uri,

        [Parameter( Mandatory )]
        [Microsoft.PowerShell.Commands.WebRequestMethod]
        $Method,

        [Parameter( Mandatory )]
        [Hashtable]
        $Headers,

        [Parameter( Mandatory )]
        [AtlassianPS.JiraPS.Connection]
        $RequestContext,

        [Object]
        $Body,

        [String]
        $ContentType,

        [ValidateRange(0, [int]::MaxValue)]
        [Int]
        $TimeoutSec = 100,

        [String]
        $InFile,

        [String]
        $OutFile,

        [ValidateNotNullOrEmpty()]
        [String]
        $DefaultContentType = "application/json; charset=utf-8"
    )

    $requestHeaders = $Headers.Clone()
    if ($requestHeaders.ContainsKey('Content-Type')) {
        if ($ContentType) { throw 'Supply ContentType or the Content-Type header, not both.' }
        $ContentType = $requestHeaders['Content-Type']
        $requestHeaders.Remove('Content-Type')
    }
    $authorization = $RequestContext.GetAuthorizationHeader()
    if ($authorization) { $requestHeaders['Authorization'] = $authorization }

    $splatParameters = @{
        Uri                = $Uri
        Method             = $Method
        Headers            = $requestHeaders
        WebSession         = $RequestContext.GetWebSession()
        UseBasicParsing    = $true
        MaximumRedirection = 0
        ErrorAction        = "Stop"
        Verbose            = $false
        Debug              = $false
    }
    if ($TimeoutSec -gt 0) { $splatParameters["TimeoutSec"] = $TimeoutSec }

    if ($PSBoundParameters.ContainsKey('Body')) {
        if (-not $ContentType) { $ContentType = $DefaultContentType }

        # Older PowerShell versions encode a string Body as ISO-8859-1, so text is sent as UTF-8 bytes.
        if ($Body -is [Byte[]]) { $splatParameters['Body'] = $Body }
        else {
            $text = if ($Body -is [String]) { $Body }
            elseif ($ContentType -notmatch '^application/(?:json|[\w.+-]+\+json)(?:\s*;|$)') {
                throw 'Structured Body values require a JSON ContentType. Supply a string or byte array for other formats.'
            }
            elseif ($null -eq $Body) { 'null' }
            else { ConvertTo-Json -InputObject $Body -Depth 100 -Compress -ErrorAction Stop }
            $splatParameters['Body'] = [Text.Encoding]::UTF8.GetBytes($text)
        }
    }
    if ($ContentType) { $splatParameters['ContentType'] = $ContentType }

    if ($InFile) { $splatParameters["InFile"] = $InFile }
    if ($OutFile) {
        $splatParameters['OutFile'] = $OutFile
        $splatParameters['PassThru'] = $true
    }

    $splatParameters
}

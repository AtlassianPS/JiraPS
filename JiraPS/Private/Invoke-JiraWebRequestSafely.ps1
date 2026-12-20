function Invoke-JiraWebRequestSafely {
    <#
    .SYNOPSIS
        Capture a web response or request error while suppressing download progress.
    .DESCRIPTION
        Request headers are removed from the web session, the response and the error record afterwards, also when the request fails.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [Hashtable]
        $SplatParameters
    )

    $oldProgressPreference = $progressPreference
    $progressPreference = 'silentlyContinue'

    $webResponse = $null
    $exception = $null
    $previousProtocol = Set-TlsLevel -Tls12
    try {
        $webResponse = Invoke-WebRequest @SplatParameters
    }
    catch {
        $exception = $_
        $webResponse = $exception.Exception.Response
    }
    finally {
        Set-TlsLevel -Revert $previousProtocol
        $progressPreference = $oldProgressPreference
        # Invoke-WebRequest copies request headers, including Authorization, into the session and sends them with every later request.
        if ($SplatParameters['WebSession']) { $SplatParameters['WebSession'].Headers.Clear() }
        # PowerShell 7 links the sent request to the response, and both editions make it the target of the error record.
        foreach ($request in @($webResponse.BaseResponse.RequestMessage, $webResponse.RequestMessage, $exception.TargetObject)) {
            if ($null -ne $request.Headers) { $request.Headers.Clear() }
        }
    }

    [PSCustomObject]@{
        WebResponse = $webResponse
        Exception   = $exception
    }
}

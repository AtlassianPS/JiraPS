function Resolve-ErrorWebResponse {
    <#
    .SYNOPSIS
        Read an HTTP failure response and report Jira errors through the calling command.
    #>
    [CmdletBinding()]
    param (
        $Exception,

        $StatusCode,

        [ValidateNotNullOrEmpty()]
        [System.Management.Automation.PSCmdlet]
        $Cmdlet = $PSCmdlet
    )

    begin {
        $responseBody = $null
        if ($PSVersionTable.PSEdition -eq 'Core') { $responseBody = $Exception.ErrorDetails.Message }
        elseif ($Exception.Exception.Response) {
            $responseStream = $Exception.Exception.Response.GetResponseStream()
            if ($null -ne $responseStream) {
                $readStream = [System.IO.StreamReader]::new($responseStream)
                try {
                    $responseBody = $readStream.ReadToEnd()
                }
                finally {
                    $readStream.Dispose()
                }
            }
        }

        $exception = "Invalid Server Response"
        $errorId = "InvalidResponse.Status$($StatusCode.value__)"
        $errorCategory = "InvalidResult"

        if ($responseBody) {
            # Clear the body in case it is not a JSON (but rather html)
            if ($responseBody -match "^[\s\t]*\<html\>") {
                Write-AtlassianDebugMessage "The HTTP $([int]$StatusCode) response is HTML instead of JSON. Reporting a generic error."
                $responseBody = '{"errorMessages": "Invalid server response. HTML returned."}'
            }

            try {
                $responseObject = ConvertFrom-Json -InputObject $responseBody -ErrorAction Stop

                $allErrors = [System.Collections.Generic.List[string]]::new()
                if ($null -ne $responseObject.errorMessages) {
                    foreach ($_error in @($responseObject.errorMessages)) {
                        $messageText = "$_error".Trim()
                        if ($messageText) { $null = $allErrors.Add($messageText) }
                    }
                }
                if ($null -ne $responseObject.message) {
                    $messageText = "$($responseObject.message)".Trim()
                    if ($messageText) { $null = $allErrors.Add($messageText) }
                }
                if ($null -ne $responseObject.errors) {
                    if ($responseObject.errors -is [PSCustomObject]) {
                        foreach ($property in $responseObject.errors.PSObject.Properties) {
                            $messageText = "$($property.Value)".Trim()
                            if (-not $messageText) { continue }

                            $fieldName = "$($property.Name)".Trim()
                            if ($fieldName) { $null = $allErrors.Add("${fieldName}: $messageText") }
                            else { $null = $allErrors.Add($messageText) }
                        }
                    }
                    else {
                        foreach ($_error in @($responseObject.errors)) {
                            $messageText = "$_error".Trim()
                            if ($messageText) { $null = $allErrors.Add($messageText) }
                        }
                    }
                }

                if ($allErrors.Count -eq 0) { throw "Unable to handle error" }

                foreach ($_error in $allErrors) {
                    $writeErrorSplat = @{
                        Exception    = $exception
                        ErrorId      = $errorId
                        Category     = $errorCategory
                        Message      = $_error
                        TargetObject = $targetObject
                        Cmdlet       = $Cmdlet
                    }
                    WriteError @writeErrorSplat
                }
            }
            catch [ArgumentException] {
                Write-AtlassianDebugMessage "The HTTP $([int]$StatusCode) response is not JSON. Reporting its text as the error."
                $writeErrorSplat = @{
                    Exception    = $exception
                    ErrorId      = $errorId
                    Category     = $errorCategory
                    Message      = $responseBody
                    TargetObject = $targetObject
                    Cmdlet       = $Cmdlet
                }
                WriteError @writeErrorSplat
            }
            catch {
                $writeErrorSplat = @{
                    Exception    = $exception
                    ErrorId      = $errorId
                    Category     = $errorCategory
                    Message      = "An unknown error occurred."
                    TargetObject = $targetObject
                    Cmdlet       = $Cmdlet
                }
                WriteError @writeErrorSplat
            }
        }
        else {
            Write-AtlassianDebugMessage "The HTTP $([int]$StatusCode) response has no body. Reporting its status as the error."
            $writeErrorSplat = @{
                Exception = $exception
                ErrorId   = $errorId
                Category  = $errorCategory
                Message   = "Server responded with $StatusCode"
                Cmdlet    = $Cmdlet
            }
            WriteError @writeErrorSplat
        }
    }
}

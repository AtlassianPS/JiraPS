function ConvertTo-JiraTable {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    [OutputType([System.String])]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ValueFromRemainingArguments )]
        [ValidateNotNull()]
        [PSObject[]]
        $InputObject,

        [Object[]]
        $Property
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        $headers = New-Object -TypeName System.Collections.ArrayList
        $thisLine = New-Object -TypeName System.Text.StringBuilder
        $allText = New-Object -TypeName System.Text.StringBuilder

        $headerDefined = $false

        $n = [System.Environment]::NewLine

        if ($Property) {
            if ($Property -eq '*') { Write-DebugMessage -Cmdlet $PSCmdlet "-Property * was passed. Adding all properties." }
            else {

                foreach ($p in $Property) {
                    Write-DebugMessage -Cmdlet $PSCmdlet "Adding header [$p]"
                    [void] $headers.Add($p.ToString())
                }

                $headerString = "||$(($headers.ToArray()) -join '||')||"
                Write-DebugMessage -Cmdlet $PSCmdlet "Full header: [$headerString]"
                [void] $allText.Append($headerString)
                $headerDefined = $true
            }
        }
        else {
            Write-DebugMessage -Cmdlet $PSCmdlet "Property parameter was not specified. Checking first InputObject for property names."
        }
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        foreach ($i in $InputObject) {
            if (-not ($headerDefined)) {
                # This should only be called if Property was not supplied and this is the first object in the InputObject array.
                if ($Property -and $Property -eq '*') {
                    Write-DebugMessage -Cmdlet $PSCmdlet "Adding all properties from the first object"
                    foreach ($a in $i.PSObject.Properties) {
                        Write-DebugMessage -Cmdlet $PSCmdlet "Adding header [$($a.Name)]"
                        [void] $headers.Add($a.Name)
                    }
                }
                else {

                    # TODO: find a way to format output objects based on PowerShell's own Format-Table
                    # Identify default table properties if possible and use them to create a Jira table

                    if ($i.PSStandardMembers.DefaultDisplayPropertySet) {
                        Write-DebugMessage -Cmdlet $PSCmdlet "Identifying default properties for type [$($i.GetType())]"
                        $propertyNames = $i.PSStandardMembers.DefaultDisplayPropertySet.ReferencedPropertyNames
                        foreach ($p in $propertyNames) {
                            Write-DebugMessage -Cmdlet $PSCmdlet "Adding header [$p]"
                            [void] $headers.Add($p)
                        }
                    }
                    else {
                        Write-DebugMessage -Cmdlet $PSCmdlet "No default format data exists for type [$($i.GetType())]. All properties will be used."
                        foreach ($a in $i.PSObject.Properties) {
                            Write-DebugMessage -Cmdlet $PSCmdlet "Adding header [$($a.Name)]"
                            [void] $headers.Add($a.Name)
                        }
                    }
                }

                $headerString = "||$(($headers.ToArray()) -join '||')||"
                Write-DebugMessage -Cmdlet $PSCmdlet "Full header: [$headerString]"
                [void] $allText.Append($headerString)
                $headerDefined = $true
            }

            Write-DebugMessage -Cmdlet $PSCmdlet "Processing object of type [$($i.GetType())]"
            [void] $thisLine.Clear()
            [void] $thisLine.Append("$n|")

            foreach ($h in $headers) {
                $value = $i.$h
                if ($value) {
                    Write-DebugMessage -Cmdlet $PSCmdlet "Adding property [$h]"
                    [void] $thisLine.Append("$value|")
                }
                else {
                    Write-DebugMessage -Cmdlet $PSCmdlet "Property [$h] does not exist on this object."
                    [void] $thisLine.Append(' |')
                }
            }

            [void] $allText.Append($thisLine.ToString())
        }
    }

    end {
        Write-Output $allText.ToString()

        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}


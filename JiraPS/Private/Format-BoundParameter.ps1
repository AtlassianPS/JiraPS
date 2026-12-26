function Format-BoundParameter {
    <#
    .SYNOPSIS
        Format bound command parameters for a trace, with secrets redacted.

    .DESCRIPTION
        Redacts values whose parameter names contain Credential, Password, Token, Secret, Cookie, Authorization, Headers or Body.
        A Headers dictionary becomes one line that lists its valid HTTP header names.
        Only Accept and Content-Type show their values, and only when those are single-line printable ASCII strings.
        PSCredential and SecureString values are redacted regardless of their parameter names.
        Values typed as Uri omit user information, queries and fragments.
        Network-relative URIs are redacted entirely.
        Other strings, primitive and enum values, switches and nulls are preserved; complex objects become type names.

    .EXAMPLE
        Format-BoundParameter -BoundParameters $BoundParameters -Cmdlet $Cmdlet

        Returns a heading and one line per parameter.
    #>
    [CmdletBinding()]
    [OutputType([String])]
    param(
        [Parameter( Mandatory )]
        [System.Collections.IDictionary]
        $BoundParameters,

        [Parameter( Mandatory )]
        [System.Management.Automation.PSCmdlet]
        $Cmdlet
    )

    $parameterSet = if ($Cmdlet.ParameterSetName -ne '__AllParameterSets') { " (parameter set $($Cmdlet.ParameterSetName))" }

    # One line per parameter: a table cuts or drops values to fit the console width.
    $lines = foreach ($key in $BoundParameters.Keys) {
        $value = $BoundParameters[$key]
        $text = if ($key -eq 'Headers' -and $value -is [System.Collections.IDictionary]) {
            # GetEnumerator, because member access would return the values of headers named Keys or Values.
            $headers = foreach ($entry in $value.GetEnumerator()) {
                $name = $entry.Key
                if ($name -isnot [String] -or $name -cnotmatch '\A[0-9A-Za-z!#$%&''*+.^_`|~-]+\z') {
                    '[INVALID NAME]=[REDACTED]'
                }
                elseif ($name -in 'Accept', 'Content-Type' -and
                    $entry.Value -is [String] -and $entry.Value -cmatch '\A[\t\x20-\x7E]*\z'
                ) {
                    "$name='$($entry.Value -replace "'", "''")'"
                }
                else { "$name=[REDACTED]" }
            }
            "@{$($headers -join '; ')}"
        }
        elseif ($key -match 'Credential|Password|Token|Secret|Cookie|Authorization|Headers|Body' -or
            $value -is [PSCredential] -or $value -is [SecureString]
        ) {
            '[REDACTED]'
        }
        elseif ($null -eq $value) { '' }
        elseif ($value -is [Uri]) {
            if ($value.IsAbsoluteUri) { $value.GetComponents([UriComponents]'SchemeAndServer, Path', [UriFormat]::UriEscaped) }
            elseif ($value.OriginalString.StartsWith('//')) { '[REDACTED]' }
            else { ($value.OriginalString -split '[?#]', 2)[0] }
        }
        elseif ($value -is [String] -or $value.GetType().IsPrimitive -or $value -is [Switch] -or $value -is [Enum]) { $value }
        else { "[$($value.GetType().FullName)]" }

        "    ${key}: $text"
    }

    @("PSBoundParameters:$parameterSet") + $lines -join [Environment]::NewLine
}

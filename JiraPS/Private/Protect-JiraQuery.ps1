function Protect-JiraQuery {
    <#
    .SYNOPSIS
        Returns a readable URL query with secret values redacted for diagnostic traces.
    .DESCRIPTION
        Configuration redacts parameters by name, but the query reaches it as one string.
        This helper redacts the values of the same names and of common API key names, and keeps other values, such as JQL.
        A value that contains another query with such a name, a URL that can contain user information, or the text of an object is redacted entirely.
    #>
    [CmdletBinding()]
    [OutputType([String])]
    param(
        # Encoded query of the request URL
        [Parameter( Mandatory )]
        [AllowEmptyString()]
        [String]
        $Query
    )

    # The first line has the names that Protect-BoundParameter in Configuration redacts.
    $secretName = 'credential|password|token|secret|cookie|authorization|headers|body' +
    '|(?:api|access|auth|private|subscription)[\W_]*key|passwd|passphrase|pwd|bearer|jwt|session|signature' +
    # Only as whole words, because "path" and "assign" contain them.
    '|(?<![a-z])(?:pat|sig)(?![a-z])'

    # A name or value that was encoded twice must not hide a secret.
    $decodeFully = {
        param([String]$Text)
        do {
            $previous = $Text
            $Text = [System.Web.HttpUtility]::UrlDecode($previous)
        } while ($Text -cne $previous)
        $Text
    }

    $pairs = foreach ($pair in $Query.TrimStart('?').Split('&')) {
        if (-not $pair) { continue }
        $encodedName, $encodedValue = $pair -split '=', 2
        $name = & $decodeFully $encodedName
        $value = & $decodeFully $encodedValue

        # Lowercase with the invariant culture, because a Turkish culture does not match I with i.
        # Decoding can put any character into the user information of a URL, so every @ after // counts.
        $isSecret = $name.ToLowerInvariant() -cmatch $secretName -or
        $value.ToLowerInvariant() -cmatch "(?:^|[?&;#])[^?&;#=\s]*(?:$secretName)[^?&;#=\s]*=" -or
        $value -match '(?s)//.*@' -or
        # The text of an object lists its properties, which can have any name.
        $value -like '*@{*'
        $shownValue = if ($isSecret) { '[REDACTED]' } else { [System.Web.HttpUtility]::UrlDecode($encodedValue) }
        # An encoded equals sign can move a value into the name.
        "$($name.Split('=')[0])=$shownValue"
    }
    if (-not $pairs) { return '' }

    # Line breaks, terminal escapes and invisible formatting characters could forge or hide log entries.
    '?' + ($pairs -join '&') -replace '[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]', ' '
}

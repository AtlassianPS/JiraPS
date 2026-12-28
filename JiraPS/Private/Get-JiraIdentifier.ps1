function Get-JiraIdentifier {
    <#
    .SYNOPSIS
        Return the value that identifies a Jira object in a message.
    #>
    [CmdletBinding()]
    [OutputType( [String] )]
    param(
        [Parameter( Mandatory, Position = 0 )]
        [AllowNull()]
        [Object]
        $InputObject
    )

    # The key of a Data Center user is internal, and a group name is unique and easier to read than its ID.
    $properties = if ($InputObject -is [AtlassianPS.JiraPS.User] -or $InputObject -is [AtlassianPS.JiraPS.Group]) {
        'AccountId', 'Name', 'Id', 'DisplayName'
    }
    else { 'Key', 'Id', 'Name' }

    foreach ($property in $properties) {
        if ("$($InputObject.$property)") { return "$($InputObject.$property)" }
    }

    # An object piped to a text parameter arrives as "@{Name=Value; ...}", which can contain a token.
    if ("$InputObject" -like '@{*') { '[REDACTED]' } else { "$InputObject" }
}

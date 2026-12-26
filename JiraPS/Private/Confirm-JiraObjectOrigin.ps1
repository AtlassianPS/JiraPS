function Confirm-JiraObjectOrigin {
    <#
    .SYNOPSIS
        Stop a command from using an object that was read through a different Jira connection.

    .DESCRIPTION
        IDs, keys and names are unique only within one Jira site.
        Version 10001 or customfield_10010 on one site is an unrelated item on another.
        A command that is given an object read through one connection, but runs against another, would otherwise read, change or delete the item with the same ID on the wrong site.
        Commands call this before they use an object's ID, key or name.

        The object's origin is its RestUrl or Self.
        Objects that Jira returns without a resource URL, such as fields, carry the site they were read from in SourceUri.
        A bare identifier, such as a key passed as a string, has no origin and passes.
        Only the site is compared, so two accounts on the same site can share objects.

        Throws a script-terminating error with the ID 'JiraObjectOrigin.OtherConnection' when the origin is another site.

    .EXAMPLE
        Confirm-JiraObjectOrigin -InputObject $version -RequestContext $RequestContext

        Throws when $version.RestUrl does not belong to the selected connection.
    #>
    [CmdletBinding()]
    param(
        [Parameter( Mandatory )]
        [Object]
        $InputObject,

        [Parameter( Mandatory )]
        [AtlassianPS.JiraPS.Connection]
        $RequestContext
    )

    foreach ($uri in @($InputObject.RestUrl, $InputObject.Self, $InputObject.SourceUri)) {
        if (-not $uri) { continue }
        # A site root has no resource path. A gateway can also identify its site by the direct URL or the custom domain it was opened with.
        if ([Uri]$uri -in @($RequestContext.BaseUri, $RequestContext.SiteUri, $RequestContext.Uri)) { continue }

        $resolveError = $null
        try { $resource = Resolve-JiraResourceUri -Uri $uri -RequestContext $RequestContext }
        catch {
            $resource = $null
            $resolveError = $_.Exception
        }
        # Two Jira installations can share a host, with one at / and another at /jira.
        $prefix = $RequestContext.BaseUri.AbsolutePath.TrimEnd('/') + '/rest/'
        if ($resource -and $resource.AbsolutePath.StartsWith($prefix, [StringComparison]::Ordinal)) { continue }

        # Leave out user information, query and fragment, which can hold secrets.
        # Anything but an HTTP address has no reliable parts to leave out, so none of it is repeated.
        $originUri = [Uri]$uri
        $origin = if ($originUri.IsAbsoluteUri -and $originUri.Scheme -in @('http', 'https')) {
            "'$($originUri.GetComponents([UriComponents]'Scheme, Host, Port, Path', [UriFormat]::UriEscaped))'"
        }
        else { 'an invalid address' }
        $message = "The $($InputObject.PSObject.TypeNames[0]) was read from $origin, which does not belong to the selected connection endpoint '$($RequestContext.Name)' ($($RequestContext.BaseUri)). Read it again with -Connection '$($RequestContext.Name)', or pass its key or ID instead."
        $exception = [System.ArgumentException]::new($message, $resolveError)
        $errorRecord = [System.Management.Automation.ErrorRecord]::new($exception, 'JiraObjectOrigin.OtherConnection', 'InvalidArgument', $InputObject)
        # ThrowError stops only the caller's current statement, so the caller would go on to send its request to the wrong site.
        throw $errorRecord
    }
}

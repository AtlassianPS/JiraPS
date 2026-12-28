function Resolve-JiraEndpoint {
    <#
    .SYNOPSIS
        Apply the Jira Cloud rules to an endpoint and discover the Cloud gateway for a site API token.
    .DESCRIPTION
        The connection registry has already checked that the URI is an absolute HTTP(S) URI without user information, query or fragment.
        Discovery sends the supplied non-secret headers, such as the routing headers of a saved server, to the site.
        It sends no credentials and follows one redirect to the address where Jira opens, which then names the site.
        With saved headers it follows none, because they are only for the configured site.
        API tokens exist only in Jira Cloud, so any site is asked for its cloudId; Atlassian answers on a custom domain too.
    #>
    [CmdletBinding()]
    param(
        [Parameter( Mandatory )]
        [Uri]
        $Uri,

        [Switch]
        $ApiToken,

        [Hashtable]
        $Headers = @{}
    )

    if (($ApiToken -or $Uri.Host -eq 'api.atlassian.com' -or $Uri.Host -match '^[a-z0-9-]+\.atlassian\.net$') -and $Uri.Scheme -ne 'https') {
        throw 'Jira Cloud requires HTTPS.'
    }

    $base = $Uri.AbsoluteUri.TrimEnd('/')
    if ($Uri.Host -eq 'api.atlassian.com') {
        $match = [regex]::Match($Uri.AbsolutePath.TrimEnd('/'), '^/ex/jira/(?<id>[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})$')
        if (-not $match.Success -or $Uri.Port -ne 443 -or [Guid]$match.Groups['id'].Value -eq [Guid]::Empty) { throw 'Expected a Jira gateway endpoint with a valid cloudId.' }
        return @{
            BaseUri = [Uri]$base
            CloudId = $match.Groups['id'].Value
            SiteUri = $null
        }
    }

    if ($ApiToken) {
        if ($Uri.AbsolutePath -ne '/') { throw 'Supply the normal Jira Cloud site origin.' }
        $discoveryUri = [Uri]($Uri.GetLeftPart('Authority') + '/_edge/tenant_info')
        try {
            $tenant = Invoke-JiraRequest -Uri $discoveryUri -Headers $Headers -Discovery
            $site = [Uri]$tenant.ResponseUri
            $id = [Guid]::Empty
            if (
                $site.Scheme -ne 'https' -or
                $site.PathAndQuery -cne $discoveryUri.PathAndQuery
            ) {
                throw 'Unsupported redirect.'
            }
            if (
                -not $tenant.cloudId -or
                -not [Guid]::TryParse([String]$tenant.cloudId, [ref]$id) -or
                $id -eq [Guid]::Empty
            ) {
                throw 'Invalid cloudId response.'
            }
        }
        catch {
            throw "Jira Cloud discovery failed at /_edge/tenant_info on $($Uri.Host). Use the address your browser shows after Jira opens. API tokens work only with Jira Cloud. For Jira Data Center, use -PersonalAccessToken."
        }
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Message "Jira Cloud site $($site.Host) uses the gateway for cloudId $id." -Cmdlet $PSCmdlet -Verbose:($VerbosePreference -notin 'SilentlyContinue', 'Ignore')
        return @{
            BaseUri = [Uri]("https://api.atlassian.com/ex/jira/$id")
            SiteUri = [Uri]$site.GetLeftPart('Authority')
            CloudId = $id.ToString()
        }
    }

    @{
        BaseUri = [Uri]$base
        SiteUri = [Uri]$base
        CloudId = $null
    }
}

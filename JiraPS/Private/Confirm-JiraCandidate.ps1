function Confirm-JiraCandidate {
    <#
    .SYNOPSIS
        Resolve the Jira endpoint of a candidate connection and validate its deployment and identity before it is registered.

    .DESCRIPTION
        Sets the candidate's endpoint and validation result, or throws.
        The caller disposes the candidate when this fails.

    .EXAMPLE
        Confirm-JiraCandidate -Candidate $candidate

        Validates the candidate created by Connect-Jira.
    #>
    [CmdletBinding()]
    param(
        [Parameter( Mandatory )]
        [AtlassianPS.Connection]
        $Candidate
    )

    $endpoint = Resolve-JiraEndpoint -Uri $Candidate.BaseUri -ApiToken:($Candidate.AuthenticationMode -eq 'ApiToken') -Headers $Candidate.GetRequestHeaders($Candidate.BaseUri)
    $Candidate.SetEndpoint($endpoint.BaseUri, $endpoint.SiteUri, $endpoint.CloudId)
    # The address Jira reports can replace SiteUri below, so the connection keeps the address that answered a redirect.
    if (
        $endpoint.SiteUri -and
        $endpoint.SiteUri.GetLeftPart('Authority') -ne $Candidate.Uri.GetLeftPart('Authority')
    ) {
        $Candidate | Add-Member -NotePropertyName DiscoveredUri -NotePropertyValue $endpoint.SiteUri
    }

    $verbose = $VerbosePreference -notin 'SilentlyContinue', 'Ignore'

    # Jira serves serverInfo without permissions, so it names the deployment but does not prove the credentials.
    # A blocked resource counts as metadata without any properties.
    $info = [PSCustomObject]@{}
    try {
        $info = Invoke-JiraRequest -Uri '/rest/api/2/serverInfo' -RequestContext $Candidate -ErrorAction Stop
    }
    catch {
        # A proxy or app can block the resource; 401 rejects the credentials and other failures mean a broken endpoint.
        if ($_.FullyQualifiedErrorId -notmatch '^InvalidResponse\.Status(403|404|405)(,|$)') { throw }
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Message 'Jira server information is unavailable.' -Cmdlet $PSCmdlet -Verbose:$verbose
    }

    $metadataDeployment = if (-not [String]::IsNullOrWhiteSpace($info.deploymentType)) { $info.deploymentType }
    # Jira always answers with one object, so any other JSON came from something else and must not pass as missing metadata.
    if ($info -isnot [System.Management.Automation.PSCustomObject] -or
        ($null -ne $info.baseUrl -and $info.baseUrl -isnot [String]) -or
        ($null -ne $info.deploymentType -and $info.deploymentType -isnot [String]) -or
        ($metadataDeployment -and $metadataDeployment -notin @('Cloud', 'Server', 'Data Center')) -or
        ($info.product -and $info.product -ne 'Jira')
    ) {
        throw 'The endpoint did not return recognizable Jira server information.'
    }

    $gatewayDeployment = if ($Candidate.CloudId) { 'Cloud' }

    # A Cloud custom domain names its site here but refuses API tokens, so the requests go to the site's atlassian.net address.
    # The caller's host chose that address, and it has already received the credentials with this request.
    [Uri]$reportedSite = $null
    if ($metadataDeployment -eq 'Cloud' -and -not $Candidate.CloudId -and $Candidate.BaseUri.Host -notmatch '\.atlassian\.net$' -and
        [Uri]::TryCreate([String]$info.baseUrl, [UriKind]::Absolute, [ref]$reportedSite) -and
        $reportedSite.Host -match '^[a-z0-9-]+\.atlassian\.net$'
    ) {
        $Candidate.SetEndpoint("https://$($reportedSite.Host)", $Candidate.BaseUri, $null)
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Message "$($Candidate.SiteUri.Host) is a custom domain. Requests go to its Jira Cloud site $($reportedSite.Host)." -Cmdlet $PSCmdlet -Verbose:$verbose
    }

    $username = $null
    $identityDeployment = $null
    $identity = $null
    if ($Candidate.AuthenticationMode -ne 'Anonymous') {
        # Only myself rejects invalid credentials, and it returns the account; anonymous callers get HTTP 401, so they skip it.
        $identity = Invoke-JiraRequest -Uri '/rest/api/2/myself' -RequestContext $Candidate -ErrorAction Stop
        $hasAccountId = $identity.accountId -is [String] -and -not [String]::IsNullOrWhiteSpace($identity.accountId)
        $hasName = $identity.name -is [String] -and -not [String]::IsNullOrWhiteSpace($identity.name)
        if (-not $hasAccountId -and -not $hasName) { throw 'Jira did not validate the supplied identity.' }
        if ($hasAccountId -and $hasName) { throw 'Jira returned ambiguous identity information containing both accountId and name.' }

        $identityDeployment = if ($hasAccountId) { 'Cloud' } else { 'Server' }
        $username = if ($hasAccountId) { $identity.accountId } else { $identity.name }
    }

    [Uri]$identityUri = $null
    $null = [Uri]::TryCreate([String]$identity.self, [UriKind]::Absolute, [ref]$identityUri)
    # Every Cloud site shares the gateway host, so a self link there must name the site this connection was opened for.
    if ($Candidate.CloudId -and $identityUri.Host -eq $Candidate.BaseUri.Host -and
        -not $identityUri.AbsoluteUri.StartsWith($Candidate.BaseUri.AbsoluteUri.TrimEnd('/') + '/', [StringComparison]::OrdinalIgnoreCase)
    ) {
        throw 'The Jira Cloud gateway returned the identity of another site.'
    }

    $resolvedDeployment = $null
    $resolvedSource = $null
    $sources = [Ordered]@{ serverInfo = $metadataDeployment; gateway = $gatewayDeployment; myself = $identityDeployment }
    foreach ($source in $sources.Keys) {
        $deployment = $sources[$source]
        if (-not $deployment) { continue }
        if (-not $resolvedDeployment) {
            $resolvedDeployment = $deployment
            $resolvedSource = $source
        }

        # Cloud always reports Cloud and an accountId, and Data Center never returns an accountId, so only a proxy or another product in front of the endpoint disagrees.
        # Commands choose the Cloud or Server API by this result, so a wrong family would fail later with misleading errors.
        if (($deployment -eq 'Cloud') -ne ($resolvedDeployment -eq 'Cloud')) {
            throw 'Conflicting Jira deployment information from serverInfo, the gateway or myself.'
        }
    }
    # Cloud always discloses its deployment, so an endpoint without deployment information is self-hosted.
    if (-not $resolvedDeployment) {
        $resolvedDeployment = 'Server'
        $resolvedSource = 'missing deployment information'
    }
    AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Message "Jira deployment $resolvedDeployment from $resolvedSource." -Cmdlet $PSCmdlet -Verbose:$verbose

    # A gateway URI names no site, and a custom domain is not the only address of its site, so the address in Jira's own links comes from Jira.
    # The connection sends requests for site links to the gateway, so the site address never receives the credentials.
    if ($Candidate.CloudId) {
        $siteAddress = $info.baseUrl
        if ($null -eq $siteAddress -and $identityUri -and $identityUri.Host -ne $Candidate.BaseUri.Host -and
            $identityUri.AbsolutePath.StartsWith('/rest/', [StringComparison]::Ordinal)
        ) {
            $siteAddress = $identityUri.GetLeftPart('Authority')
        }

        if ($null -ne $siteAddress) {
            [Uri]$siteUri = $null
            if ([Uri]::TryCreate($siteAddress, [UriKind]::Absolute, [ref]$siteUri) -and
                $siteUri.Scheme -eq 'https' -and $siteUri.Host -ne $Candidate.BaseUri.Host -and $siteUri.PathAndQuery -eq '/' -and -not ($siteUri.UserInfo -or $siteUri.Fragment)
            ) {
                $Candidate.SetEndpoint($Candidate.BaseUri, $siteUri, $Candidate.CloudId)
            }
            # Site discovery has already named the site, so only an explicit gateway depends on this address.
            elseif (-not $Candidate.SiteUri) { throw 'Jira Cloud baseUrl or myself.self must identify a valid HTTPS site origin.' }
        }
    }
    # Behind a proxy, a port forward or a second DNS name, Data Center links name another address than the endpoint.
    # The self link shows the address Jira uses in its links; baseUrl is the configured one, which can differ from it.
    elseif ($resolvedDeployment -ne 'Cloud') {
        $siteAddress = if ($identityUri.AbsoluteUri -match '^(.+?)/rest/api/') { $Matches[1] } else { $info.baseUrl }
        [Uri]$siteUri = $null
        if ([Uri]::TryCreate([String]$siteAddress, [UriKind]::Absolute, [ref]$siteUri) -and $siteUri.Scheme -in @('http', 'https') -and
            -not ($siteUri.UserInfo -or $siteUri.Query -or $siteUri.Fragment)
        ) {
            $Candidate.SetEndpoint($Candidate.BaseUri, $siteUri, $null)
            if ($Candidate.SiteUri -ne $Candidate.BaseUri) {
                AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Message "Jira names this site $($Candidate.SiteUri) in its links. Requests go to $($Candidate.BaseUri)." -Cmdlet $PSCmdlet -Verbose:$verbose
            }
        }
    }

    $Candidate.SetValidationResult($resolvedDeployment, $username)
}

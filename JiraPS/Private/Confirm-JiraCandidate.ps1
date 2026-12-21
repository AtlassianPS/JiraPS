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

    $info = $null
    try {
        $info = Invoke-JiraRequest -Uri '/rest/api/2/serverInfo' -RequestContext $Candidate -ErrorAction Stop
    }
    catch {
        if ($_.FullyQualifiedErrorId -notmatch '^InvalidResponse\.Status(403|404|405)(,|$)') { throw }
        Write-Verbose 'Jira server information is unavailable.'
    }

    if (($null -ne $info.deploymentType -and
            ($info.deploymentType -isnot [String] -or
            (-not [String]::IsNullOrWhiteSpace($info.deploymentType) -and $info.deploymentType -notin @('Cloud', 'Server', 'Data Center')))) -or
        ($info.product -and $info.product -ne 'Jira')
    ) {
        throw 'The endpoint did not return recognizable Jira server information.'
    }

    $metadataDeployment = if (-not [String]::IsNullOrWhiteSpace($info.deploymentType)) { $info.deploymentType }
    $gatewayDeployment = if ($Candidate.CloudId) { 'Cloud' }

    if ($Candidate.AuthenticationMode -eq 'Anonymous' -and -not $metadataDeployment) {
        throw 'Anonymous Jira connections require deployment metadata from /rest/api/2/serverInfo. Allow anonymous access to that endpoint or use authenticated Connect-Jira.'
    }

    $username = $null
    $identityDeployment = $null
    $identity = $null
    if ($Candidate.AuthenticationMode -ne 'Anonymous') {
        $identity = Invoke-JiraRequest -Uri '/rest/api/2/myself' -RequestContext $Candidate -ErrorAction Stop
        $hasAccountId = $identity.accountId -is [String] -and -not [String]::IsNullOrWhiteSpace($identity.accountId)
        $hasName = $identity.name -is [String] -and -not [String]::IsNullOrWhiteSpace($identity.name)
        if (-not $hasAccountId -and -not $hasName) { throw 'Jira did not validate the supplied identity.' }
        if ($hasAccountId -and $hasName) { throw 'Jira returned ambiguous identity information containing both accountId and name.' }

        $identityDeployment = if ($hasAccountId) { 'Cloud' } else { 'Server' }
        $username = if ($hasAccountId) { $identity.accountId } else { $identity.name }
    }

    $resolvedDeployment = $null
    foreach ($deployment in @($metadataDeployment, $gatewayDeployment, $identityDeployment)) {
        if (-not $deployment) { continue }
        if (-not $resolvedDeployment) { $resolvedDeployment = $deployment }

        # Preserve the first source's label while requiring agreement on the Cloud or Server API family.
        if (($deployment -eq 'Cloud') -ne ($resolvedDeployment -eq 'Cloud')) {
            throw 'Conflicting Jira deployment information from serverInfo, the gateway or myself.'
        }
    }

    if ($Candidate.CloudId -and -not $Candidate.SiteUri) {
        $siteAddress = $info.baseUrl
        if ($null -eq $siteAddress -and $identity.self) {
            [Uri]$identityUri = $null
            if (-not [Uri]::TryCreate([String]$identity.self, [UriKind]::Absolute, [ref]$identityUri) -or
                $identityUri.UserInfo -or $identityUri.Fragment
            ) {
                throw 'Jira Cloud myself.self must be a valid Jira resource URL.'
            }
            if ($identityUri.GetLeftPart('Authority') -eq $Candidate.BaseUri.GetLeftPart('Authority')) {
                $null = Resolve-JiraResourceUri -Uri $identityUri -RequestContext $Candidate
            }
            else {
                if (-not $identityUri.AbsolutePath.StartsWith('/rest/', [StringComparison]::Ordinal)) {
                    throw 'Jira Cloud myself.self must be a valid Jira resource URL.'
                }
                $siteAddress = $identityUri.GetLeftPart('Authority')
            }
        }

        if ($null -ne $siteAddress) {
            [Uri]$siteUri = $null
            if (-not [Uri]::TryCreate([String]$siteAddress, [UriKind]::Absolute, [ref]$siteUri) -or
                $siteUri.Scheme -ne 'https' -or $siteUri.Port -ne 443 -or
                $siteUri.Host -notmatch '^[a-z0-9-]+\.atlassian\.net$' -or
                $siteUri.AbsolutePath -ne '/' -or $siteUri.UserInfo -or $siteUri.Query -or $siteUri.Fragment
            ) {
                throw 'Jira Cloud baseUrl or myself.self must identify a valid HTTPS site origin.'
            }

            # Jira returns site URLs in resource links even when validation uses the gateway.
            $Candidate.SetEndpoint($Candidate.BaseUri, $siteUri, $Candidate.CloudId)
        }
    }

    $Candidate.SetValidationResult($resolvedDeployment, $username)
}

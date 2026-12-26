function Connect-Jira {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = 'Credential' )]
    [OutputType( [AtlassianPS.Connection] )]
    param(
        [Parameter( Mandatory, Position = 0, ValueFromPipelineByPropertyName )]
        [AtlassianPS.EndpointTransformation()]
        [Uri]
        $Uri,

        [Parameter( ValueFromPipelineByPropertyName )]
        [ValidateNotNullOrEmpty()]
        [String]
        $Name,

        [Parameter( Mandatory, ParameterSetName = 'Credential' )]
        [PSCredential]
        [System.Management.Automation.Credential()]
        $Credential,

        [Parameter( Mandatory, ParameterSetName = 'ApiToken' )]
        [String]
        $EmailAddress,

        [Parameter( ParameterSetName = 'ApiToken' )]
        [Object]
        $ApiToken,

        [Parameter( Mandatory, ParameterSetName = 'PersonalAccessToken' )]
        [Alias('PAT')]
        [Object]
        $PersonalAccessToken,

        [Parameter( Mandatory, ParameterSetName = 'Anonymous' )]
        [Switch]
        $Anonymous,

        [Switch]
        $Default
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        # A saved profile binds Uri and Name by property name; check its product before sending credentials anywhere.
        # Check the Type property, not the .NET type, so profiles from Select-Object, CLIXML or JSON are checked too.
        if ($null -ne $_ -and $_.PSObject.Properties['Type'] -and ($_.Type -as [AtlassianPS.ServerType]) -ne 'Jira') {
            ThrowError -ExceptionType 'System.ArgumentException' `
                -Message "The saved server '$($_.Name)' is not a Jira server." `
                -ErrorId 'JiraConnection.WrongProduct' `
                -Category InvalidArgument `
                -TargetObject $_ `
                -Cmdlet $PSCmdlet
        }
        if ($PSCmdlet.ParameterSetName -eq 'Anonymous' -and -not $Anonymous) {
            ThrowError -ExceptionType 'System.ArgumentException' `
                -Message 'Supply -Anonymous to connect without authentication.' `
                -ErrorId 'JiraConnection.AnonymousNotRequested' `
                -Category InvalidArgument `
                -Cmdlet $PSCmdlet
        }

        # Read $Name, not $PSBoundParameters: PowerShell resets pipeline-bound variables per input object, but not the dictionary.
        $connectionName = if ($Name) { $Name } elseif ($Uri.IsAbsoluteUri) { $Uri.Host }
        # Assign directly: a switch or if statement would unwrap a one-element array into a valid-looking token.
        # ApiToken is optional because PowerShell's prompt for a missing [Object] would echo the secret; NewCandidate rejects a missing token.
        $token = $ApiToken
        if ($PSCmdlet.ParameterSetName -eq 'PersonalAccessToken') { $token = $PersonalAccessToken }

        # Only a piped saved server supplies headers: without pipeline input, $_ may belong to a caller's ForEach-Object.
        $headers = $null
        if ($MyInvocation.ExpectingInput -and $null -ne $_ -and $_.PSObject.Properties['Type'] -and $_.PSObject.Properties['Headers']) {
            $headers = $_.Headers
            if ($null -ne $headers -and $headers -isnot [Hashtable]) {
                ThrowError -ExceptionType 'System.ArgumentException' `
                    -Message "The headers of the saved server '$($_.Name)' must be a hashtable." `
                    -ErrorId 'JiraConnection.InvalidHeaders' `
                    -Category InvalidArgument `
                    -Cmdlet $PSCmdlet
            }
        }
        if ($headers.PSBase.Count) {
            [Uri]$savedUri = $null
            if (-not [Uri]::TryCreate([String]$_.Uri, [UriKind]::Absolute, [ref]$savedUri) -or
                $savedUri.GetLeftPart('Authority') -ne $Uri.GetLeftPart('Authority')
            ) {
                ThrowError -ExceptionType 'System.ArgumentException' `
                    -Message "The headers of the saved server '$($_.Name)' apply only to its own URI." `
                    -ErrorId 'JiraConnection.ForeignHeaders' `
                    -Category InvalidArgument `
                    -Cmdlet $PSCmdlet
            }
        }

        $candidate = Invoke-JiraConnectionRegistry -Method NewCandidate -ArgumentList $connectionName, $Uri, $PSCmdlet.ParameterSetName, $EmailAddress, $Credential, $token, $headers
        try {
            Confirm-JiraCandidate -Candidate $candidate
            Invoke-JiraConnectionRegistry -Method Register -ArgumentList $candidate, $Default.IsPresent

            # A copy of a Data Center site can still name the original in its links, so the origin check accepts objects of one on the other.
            # A second route to the same site looks the same, so this cannot be an error.
            $candidateAddresses = @($candidate.BaseUri, $candidate.SiteUri | Where-Object { $_ })
            foreach ($other in Invoke-JiraConnectionRegistry -Method List) {
                if ('Cloud' -in @($candidate.DeploymentType, $other.DeploymentType) -or $other.BaseUri -eq $candidate.BaseUri) { continue }
                if ($other.BaseUri -in $candidateAddresses -or $other.SiteUri -in $candidateAddresses) {
                    Write-Warning "Connections '$($candidate.Name)' and '$($other.Name)' use different addresses, but Jira's links name the same site for both. If one is a copy of the other, JiraPS cannot tell their objects apart. Pass -Connection to every command."
                }
            }
        }
        catch {
            if ($PSCmdlet.ParameterSetName -eq 'Credential' -and $Uri.Host -match '\.atlassian\.net$' -and
                $_.FullyQualifiedErrorId -match '^(InvalidResponse\.Status401|AuthenticationFailed)(,|$)'
            ) {
                Write-Warning 'Jira rejected the credential. -Credential connects to the site directly and does not support scoped API tokens. For a scoped token, use -EmailAddress with -ApiToken.'
            }
            throw
        }
        finally {
            if ($candidate.State -ne 'Active') { $candidate.Dispose() }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

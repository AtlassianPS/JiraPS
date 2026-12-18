function Connect-Jira {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( DefaultParameterSetName = 'Credential' )]
    [OutputType( [AtlassianPS.Connection] )]
    param(
        [Parameter( Mandatory, Position = 0, ValueFromPipelineByPropertyName )]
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
        Write-Verbose "[$($MyInvocation.MyCommand.Name)] Function started"
    }

    process {
        Write-DebugMessage -BoundParameters $PSBoundParameters

        # A saved profile binds Uri and Name by property name; check its product before sending credentials anywhere.
        # Match the type name, so a profile read back from CLIXML is checked too.
        if ($null -ne $_ -and $_.PSObject.TypeNames -match '^(Deserialized\.)?AtlassianPS\.ServerData$' -and "$($_.Type)" -ne 'Jira') {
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

        $candidate = Invoke-JiraConnectionRegistry -Method NewCandidate -ArgumentList $connectionName, $Uri, $PSCmdlet.ParameterSetName, $EmailAddress, $Credential, $token
        try {
            Confirm-JiraCandidate -Candidate $candidate
            Invoke-JiraConnectionRegistry -Method Register -ArgumentList $candidate, $Default.IsPresent
        }
        finally {
            if ($candidate.State -ne 'Active') { $candidate.Dispose() }
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand.Name)] Complete"
    }
}

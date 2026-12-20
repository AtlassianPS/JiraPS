function Write-DebugMessage {
    <#
    .SYNOPSIS
        Forward messages and bound parameters through Configuration's redacted debug logging.
    .DESCRIPTION
        Configuration redacts credentials, headers and request bodies by parameter name.
        This helper also redacts Jira comments, which are user content.
    #>
    [CmdletBinding( DefaultParameterSetName = 'Message' )]
    param(
        [Parameter( Position = 0, ValueFromPipeline, ParameterSetName = 'Message' )]
        [String]
        $Message,

        [Parameter( Mandatory, ParameterSetName = 'BoundParameters' )]
        [System.Collections.IDictionary]
        $BoundParameters,

        [System.Management.Automation.PSCmdlet]
        $Cmdlet = (Get-Variable -Scope 1 -Name PSCmdlet -ValueOnly)
    )

    begin {
        $oldDebugPreference = $DebugPreference
        if (-not ($DebugPreference -eq "SilentlyContinue")) { $DebugPreference = 'Continue' }
    }

    process {
        $parameters = @{} + $PSBoundParameters
        if ($PSCmdlet.ParameterSetName -eq 'BoundParameters') {
            $redacted = [Ordered]@{}
            foreach ($key in $BoundParameters.Keys) {
                $redacted[$key] = $BoundParameters[$key]
                if ($key -match 'Comment$') { $redacted[$key] = '[REDACTED]' }
            }
            $parameters['BoundParameters'] = $redacted
        }
        $parameters['Cmdlet'] = $Cmdlet
        $parameters['Debug'] = $DebugPreference -ne 'SilentlyContinue'
        AtlassianPS.Configuration\Write-AtlassianDebugMessage @parameters
    }

    end {
        $DebugPreference = $oldDebugPreference
    }
}

function Set-TlsLevel {
    <#
    .SYNOPSIS
        Add TLS 1.2 to the process-wide protocols, or restore an earlier setting.
    .DESCRIPTION
        -Tls12 returns the setting it replaced.
        The caller keeps that value and passes it to -Revert in a finally block, so nested calls cannot overwrite it.
    #>
    [CmdletBinding( SupportsShouldProcess = $false )]
    [OutputType([Net.SecurityProtocolType])]
    [System.Diagnostics.CodeAnalysis.SuppressMessage('PSUseShouldProcessForStateChangingFunctions', '')]
    param (
        [Parameter(Mandatory, ParameterSetName = 'Set')]
        [Switch]$Tls12,

        [Parameter(Mandatory, ParameterSetName = 'Revert')]
        [Net.SecurityProtocolType]$Revert
    )

    begin {
        if ($Tls12) {
            $previousProtocol = [Net.ServicePointManager]::SecurityProtocol
            [Net.ServicePointManager]::SecurityProtocol = $previousProtocol -bor [Net.SecurityProtocolType]::Tls12
            $previousProtocol
        }
        # SystemDefault is 0, so test the parameter set instead of the value.
        if ($PSCmdlet.ParameterSetName -eq 'Revert') { [Net.ServicePointManager]::SecurityProtocol = $Revert }
    }
}

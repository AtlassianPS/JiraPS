function Write-DebugMessage {
    <#
    .SYNOPSIS
        Write a debug message, or a redacted trace of parameters, in the name of the calling command.

    .EXAMPLE
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        Traces the parameters the command was called with.
    #>
    [CmdletBinding( DefaultParameterSetName = 'Message' )]
    param(
        [Parameter( Position = 0, ParameterSetName = 'Message' )]
        [String]
        $Message,

        [Parameter( Mandatory, ParameterSetName = 'BoundParameters' )]
        [System.Collections.IDictionary]
        $BoundParameters,

        [Parameter( Mandatory )]
        [System.Management.Automation.PSCmdlet]
        $Cmdlet
    )

    if ($DebugPreference -in 'SilentlyContinue', 'Ignore') { return }
    if ($PSCmdlet.ParameterSetName -eq 'BoundParameters') { $Message = Format-BoundParameter -BoundParameters $BoundParameters -Cmdlet $Cmdlet }

    # -Debug means Inquire in Windows PowerShell, which would ask for confirmation at every message.
    $DebugPreference = 'Continue'
    Write-Debug "[$($Cmdlet.MyInvocation.MyCommand.Name)] $Message"
}

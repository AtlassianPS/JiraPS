function Write-VerboseMessage {
    <#
    .SYNOPSIS
        Write a verbose message, or a redacted trace of parameters, in the name of the calling command.

    .EXAMPLE
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        Writes "[<command>] Function started".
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

    if ($VerbosePreference -in 'SilentlyContinue', 'Ignore') { return }
    if ($PSCmdlet.ParameterSetName -eq 'BoundParameters') { $Message = Format-BoundParameter -BoundParameters $BoundParameters -Cmdlet $Cmdlet }

    Write-Verbose "[$($Cmdlet.MyInvocation.MyCommand.Name)] $Message"
}

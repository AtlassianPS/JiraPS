function Invoke-JiraConnectionRegistry {
    <#
    .SYNOPSIS
        Call a method of the Jira connection registry and report its errors on the calling command.

    .DESCRIPTION
        PowerShell wraps exceptions from .NET methods in "Exception calling ..." messages.
        This helper rethrows the registry's own exception as a terminating error of the calling command.
        The registry is fetched on every call because removing AtlassianPS.Configuration replaces it.

    .EXAMPLE
        Invoke-JiraConnectionRegistry -Method Find -ArgumentList $Name -Cmdlet $PSCmdlet

        Returns the Jira connection with that name, or nothing.
    #>
    [CmdletBinding()]
    param(
        [Parameter( Mandatory )]
        [ValidateSet('NewCandidate', 'Register', 'Find', 'List', 'Resolve', 'Select', 'Disconnect')]
        [String]
        $Method,

        [Object[]]
        $ArgumentList = @(),

        [System.Management.Automation.PSCmdlet]
        $Cmdlet = $((Get-Variable -Scope 1 PSCmdlet).Value)
    )

    $registry = AtlassianPS.Configuration\Get-AtlassianConnectionRegistry -Product Jira
    try {
        $registry.$Method.Invoke($ArgumentList)
    }
    catch [System.Management.Automation.MethodInvocationException] {
        $exception = $_.Exception.InnerException
        $category = if ($exception -is [ArgumentException]) { 'InvalidArgument' } else { 'InvalidOperation' }
        $errorRecord = New-Object System.Management.Automation.ErrorRecord $exception, "JiraConnection.$Method", $category, $null
        $Cmdlet.ThrowTerminatingError($errorRecord)
    }
}

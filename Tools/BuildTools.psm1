function Assert-True {
    [CmdletBinding( DefaultParameterSetName = 'ByBool' )]
    param(
        [Parameter( Position = 0, Mandatory, ParameterSetName = 'ByScriptBlock' )]
        [ScriptBlock]$ScriptBlock,
        [Parameter( Position = 0, Mandatory, ParameterSetName = 'ByBool' )]
        [Bool]$Bool,
        [Parameter( Position = 1, Mandatory )]
        [String]$Message
    )

    if ($ScriptBlock) { $Bool = & $ScriptBlock }

    if (-not $Bool) { throw $Message }
}

function Get-BuildRequirementVersion {
    [CmdletBinding()]
    [OutputType([Version])]
    param(
        [Parameter( Mandatory )]
        [String]$ModuleName
    )

    # Import-PowerShellDataFile returns only the first entry of the array in build.requirements.psd1.
    $buildRequirements = Import-LocalizedData -BaseDirectory $PSScriptRoot -FileName 'build.requirements.psd1'
    $requirement = $buildRequirements |
        Where-Object { $_.ModuleName -eq $ModuleName } |
        Select-Object -First 1

    Assert-True ([Bool]$requirement) "$ModuleName is missing from Tools/build.requirements.psd1."

    [Version]$requirement.RequiredVersion
}

Export-ModuleMember -Function Assert-True, Get-BuildRequirementVersion

$script:_TestToolsDir = $PSScriptRoot
$script:_ProjectRoot = git -C $script:_TestToolsDir rev-parse --show-toplevel
$script:_BuildRequirements = Import-PowerShellDataFile -Path (Join-Path -Path $script:_ProjectRoot -ChildPath 'Tools/build.requirements.psd1')
$script:_StandardsRequirement = $script:_BuildRequirements |
    Where-Object { $_.ModuleName -eq 'AtlassianPS.Standards' } |
    Select-Object -First 1

if (-not $script:_StandardsRequirement) { throw 'AtlassianPS.Standards is missing from Tools/build.requirements.psd1.' }

Import-Module AtlassianPS.Standards -RequiredVersion $script:_StandardsRequirement.RequiredVersion -Force -ErrorAction Stop

# These compatibility wrappers keep existing tests readable while binding JiraPS defaults
# to the shared Standards primitives.

function Initialize-TestEnvironment {
    # Pester binds InModuleScope blocks to the module loaded at discovery, and removing that module closes its connections.
    # So all files of a run share one import, until a source file changes.
    $manifest = Resolve-ModuleSource
    $moduleBase = Split-Path $manifest -Parent
    $sourceTime = (Get-ChildItem -LiteralPath $moduleBase -Recurse -File | Measure-Object -Property LastWriteTimeUtc -Maximum).Maximum
    $module = Get-Module JiraPS
    if ($module.ModuleBase -ne $moduleBase -or $module.PrivateData.TestSourceTime -ne $sourceTime) {
        $manifest = Initialize-AtlassianPSModuleTestEnvironment -ModuleName 'JiraPS' -StartPath $script:_TestToolsDir -Global
        (Get-Module JiraPS).PrivateData.TestSourceTime = $sourceTime
    }
    Clear-JiraCache
    $integrationCall = @(Get-PSCallStack | Where-Object { $_.ScriptName -match '[\\/]Integration[\\/]' }).Count -gt 0
    if (-not $integrationCall -and -not (Get-JiraConnection -Default)) {
        $null = New-TestJiraConnection -Name '__unit-fixture'
    }
    $manifest
}

function New-TestJiraConnection {
    <#
    .SYNOPSIS
        Creates a Jira connection for unit tests without contacting Jira.

    .DESCRIPTION
        The authentication parameter that is supplied picks the authentication mode; without one the connection is anonymous.
        The connection is validated and registered unless -Candidate is set.
        The first registered Jira connection becomes the default.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper that only changes the test runspace.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [String]$Name,

        [Uri]$BaseUri = 'https://jira.example.com',

        [Uri]$SiteUri,

        [String]$CloudId,

        [PSCredential]$Credential,

        [String]$EmailAddress,

        [Object]$ApiToken,

        [Object]$PersonalAccessToken,

        [Hashtable]$Headers,

        [String]$DeploymentType = 'Server',

        [String]$Username,

        [Switch]$Default,

        [Switch]$Candidate
    )

    $mode = if ($Credential) { 'Credential' }
    elseif ($ApiToken) { 'ApiToken' }
    elseif ($PersonalAccessToken) { 'PersonalAccessToken' }
    else { 'Anonymous' }
    $token = if ($ApiToken) { $ApiToken } else { $PersonalAccessToken }

    $registry = & (Get-Module JiraPS) { $script:ConnectionRegistry }
    $connection = $registry.NewCandidate($Name, $BaseUri, $mode, $EmailAddress, $Credential, $token, $Headers)
    if ($SiteUri -or $CloudId) { $connection.SetEndpoint($BaseUri, $SiteUri, $CloudId) }
    if (-not $Candidate) {
        $connection.SetValidationResult($DeploymentType, $Username)
        $null = $registry.Register($connection, $Default.IsPresent)
    }
    $connection
}

function Resolve-ModuleSource {
    Resolve-AtlassianPSModuleSource -ModuleName 'JiraPS' -StartPath $script:_TestToolsDir
}

function Resolve-ProjectRoot {
    Resolve-AtlassianPSProjectRoot -StartPath $script:_TestToolsDir
}

function Write-MockDebugInfo {
    <#
    .SYNOPSIS
        Displays debug information about mock function calls during tests.

    .DESCRIPTION
        When $VerbosePreference = 'Continue' is set in the test's BeforeAll block,
        this function displays the mocked function name and parameter values from
        the caller's scope for debugging mock behavior.

        The function formats output with color coding:
        - Mock name in cyan
        - Parameter names in yellow
        - Array/hashtable counts in magenta
        - Null/empty values in dark gray

        Arrays with 5 or fewer items display all elements. Larger collections show
        only the count. Long strings are truncated to 100 characters.

    .PARAMETER FunctionName
        The name of the mocked function being called. This is displayed as the
        mock identifier.

    .PARAMETER Params
        Array of parameter names to display values for. The function will retrieve
        the values of these parameters from the caller's scope.

    .OUTPUTS
        None. This function writes directly to the host with Write-Host for
        formatted color output.

    .EXAMPLE
        # Basic usage in a mock
        Mock Get-JiraFilter -ModuleName JiraPS {
            Write-MockDebugInfo 'Get-JiraFilter' 'Id', 'Name'
            return @{ Id = $Id; Name = $Name }
        }

        # With verbose output enabled
        BeforeAll {
            . "$PSScriptRoot/../Helpers/TestTools.ps1"
            $VerbosePreference = 'Continue'  # Enable mock debugging
        }

    .EXAMPLE
        # In Invoke-JiraMethod mock
        Mock Invoke-JiraMethod -ModuleName JiraPS {
            Write-MockDebugInfo 'Invoke-JiraMethod' 'Method', 'Uri', 'Body'
            # ... mock implementation
        }

        # Output when called:
        # 🔷 Mock: Invoke-JiraMethod
        #   [Method] = "GET"
        #   [Uri] = "https://jira.example.com/rest/api/2/filter/12345"
        #   [Body] = <null>

    .NOTES
        - This function only produces output when $VerbosePreference = 'Continue'
        - Must be called from within a Mock scriptblock to access parameter values
        - Requires the TestTools.ps1 module to be dot-sourced inside InModuleScope
        - Uses Write-Host for colored output (suppresses PSScriptAnalyzer warning)

    .LINK
        Initialize-TestEnvironment

    .LINK
        about_Preference_Variables
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessage('PSAvoidUsingWriteHost', '')]
    param(
        [Parameter(Mandatory)]
        [string]$FunctionName,

        [Parameter()]
        [string[]]$Params,

        $BoundParameters
    )

    if ($VerbosePreference -eq 'SilentlyContinue') { return }

    Write-Host "     🔷 Mock: $FunctionName" -ForegroundColor Cyan

    if ($Params) {
        foreach ($paramName in $Params) {
            $value = Get-Variable -Name $paramName -ValueOnly -ErrorAction SilentlyContinue

            if ($null -eq $value) { Write-Host "         [$paramName] = <null>" -ForegroundColor DarkGray }
            elseif ($value -is [string] -and [string]::IsNullOrEmpty($value)) {
                Write-Host "         [$paramName] = <empty string>" -ForegroundColor DarkGray
            }
            elseif ($value -is [array]) {
                Write-Host "         [$paramName] = @(" -ForegroundColor Yellow -NoNewline
                Write-Host "$($value.Count) items" -ForegroundColor Magenta -NoNewline
                Write-Host ")" -ForegroundColor Yellow
                if ($value.Count -le 5) {
                    foreach ($item in $value) {
                        Write-Host "           - $item" -ForegroundColor DarkYellow
                    }
                }
            }
            elseif ($value -is [hashtable] -or $value -is [System.Collections.IDictionary]) {
                Write-Host "         [$paramName] = @{" -ForegroundColor Yellow -NoNewline
                Write-Host "$($value.Count) keys" -ForegroundColor Magenta -NoNewline
                Write-Host "}" -ForegroundColor Yellow
            }
            else {
                $displayValue = if ($value.ToString().Length -gt 100) { "$($value.ToString().Substring(0, 97))..." }
                else { $value.ToString() }
                Write-Host "         [$paramName] = $displayValue" -ForegroundColor Yellow
            }
        }
    }
}

function Get-FileEncoding {
    <#
    .SYNOPSIS
        Attempt to determine a file type based on a BOM or file header.
    .DESCRIPTION
        This script attempts to determine file types based on a byte sequence at the beginning of the file.

        If an identifiable byte sequence is not present the file type cannot be determined using this method.
        The order signatures appear in is critical where signatures overlap. For example, UTF32-LE must be evaluated before UTF16-LE.
    .LINK
        https://en.wikipedia.org/wiki/Byte_order_mark#cite_note-b-15
        https://filesignatures.net

    .SOURCE
        https://gist.github.com/indented-automation/8e603144167c7acca4dd8f653d47441e
    #>

    [CmdletBinding()]
    [OutputType('EncodingInfo')]
    param (
        # The path to a file to analyze.
        [Parameter(Mandatory, Position = 1, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateScript( { Test-Path $_ -PathType Leaf } )]
        [Alias('FullName')]
        [String]$Path,

        # Test the file against a small set of signature definitions for binary file types.
        #
        # Identification Should be treated as tentative. Several file formats cannot be identified using the sequence at the start alone.
        [Switch]$IncludeBinary
    )

    begin {
        $signatures = [Ordered]@{
            'UTF32-LE'   = 'FF-FE-00-00'
            'UTF32be'    = '00-00-FE-FF'
            'UTF8-BOM'   = 'EF-BB-BF'
            'UTF16-LE'   = 'FF-FE'
            'UTF16be'    = 'FE-FF'
            'UTF7'       = '2B-2F-76-38', '2B-2F-76-39', '2B-2F-76-2B', '2B-2F-76-2F'
            'UTF1'       = 'F7-64-4C'
            'UTF-EBCDIC' = 'DD-73-66-73'
            'SCSU'       = '0E-FE-FF'
            'BOCU-1'     = 'FB-EE-28'
            'GB-18030'   = '84-31-95-33'
        }

        if ($IncludeBinary) {
            $signatures += [Ordered]@{
                'LNK'      = '4C-00-00-00-01-14-02-00'
                'MSEXCEL'  = '50-4B-03-04-14-00-06-00'
                'PNG'      = '89-50-4E-47-0D-0A-1A-0A'
                'MSOFFICE' = 'D0-CF-11-E0-A1-B1-1A-E1'
                '7ZIP'     = '37-7A-BC-AF-27-1C'
                'RTF'      = '7B-5C-72-74-66-31'
                'GIF'      = '47-49-46-38'
                'REGPOL'   = '50-52-65-67'
                'JPEG'     = 'FF-D8'
                'MSEXE'    = '4D-5A'
                'ZIP'      = '50-4B'
            }
        }

        # Convert sequence strings to byte arrays. Intended to simplify signature maintenance.
        [String[]]$keys = $signatures.Keys
        foreach ($name in $keys) {
            [System.Collections.Generic.List[System.Collections.Generic.List[Byte]]]$values = foreach ($value in $signatures[$name]) {
                [System.Collections.Generic.List[Byte]]$signatureBytes = foreach ($byte in $value.Split('-')) {
                    [Convert]::ToByte($byte, 16)
                }
                , $signatureBytes
            }
            $signatures[$name] = $values
        }
    }

    process {
        try {
            $Path = $pscmdlet.GetUnresolvedProviderPathFromPSPath($Path)

            $bytes = [Byte[]]::new(8)
            $stream = New-Object System.IO.StreamReader($Path)
            $null = $stream.Peek()
            $enc = $stream.CurrentEncoding
            $stream.Close()
            $stream = [System.IO.File]::OpenRead($Path)
            $null = $stream.Read($bytes, 0, $bytes.Count)
            $bytes = [System.Collections.Generic.List[Byte]]$bytes
            $stream.Close()

            if ($enc -eq [System.Text.Encoding]::UTF8) { $encoding = "UTF8" }

            foreach ($name in $signatures.Keys) {
                $sampleEncoding = foreach ($sequence in $signatures[$name]) {
                    $sample = $bytes.GetRange(0, $sequence.Count)

                    if ([System.Linq.Enumerable]::SequenceEqual($sample, $sequence)) {
                        $name
                        break
                    }
                }
                if ($sampleEncoding) {
                    $encoding = $sampleEncoding
                    break
                }
            }

            if (-not $encoding) { $encoding = "ASCII" }

            [PSCustomObject]@{
                Name      = Split-Path $Path -Leaf
                Extension = [System.IO.Path]::GetExtension($Path)
                Encoding  = $encoding
                Path      = $Path
            } | Add-Member -TypeName 'EncodingInfo' -PassThru
        }
        catch {
            $pscmdlet.WriteError($_)
        }
    }
}

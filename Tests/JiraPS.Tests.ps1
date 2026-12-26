#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

Describe "General project validation" -Tag Unit {
    BeforeAll {
        $script:manifest = Test-ModuleManifest -Path $moduleToTest -ErrorAction Stop -WarningAction SilentlyContinue
    }

    It "module uses the correct root module" {
        $manifest.RootModule | Should -Be 'JiraPS.psm1'
    }

    It "module uses the correct guid" {
        $manifest.Guid | Should -Be '4bf3eb15-037e-43b7-9e47-20a30436324f'
    }

    It "requires no other module" {
        $manifest.RequiredModules | Should -BeNullOrEmpty
    }

    It "loads in one process with AtlassianPS.Configuration, imported <Order>" -ForEach @(
        @{ Order = 'first'; First = 'JiraPS'; Second = 'AtlassianPS.Configuration' }
        @{ Order = 'second'; First = 'AtlassianPS.Configuration'; Second = 'JiraPS' }
    ) {
        # A stand-in with the type names of the real module, which compiled types of the same name would collide with.
        $configurationRoot = Join-Path $TestDrive 'AtlassianPS.Configuration'
        $null = New-Item -Path $configurationRoot -ItemType Directory -Force
        Set-Content -LiteralPath (Join-Path $configurationRoot 'AtlassianPS.Configuration.psm1') -Value @'
Add-Type -TypeDefinition 'namespace AtlassianPS { public enum ServerType { JIRA } public class Connection { } public class ConnectionRegistry { } public class EndpointTransformationAttribute : System.Attribute { } }'
'@
        $runner = Join-Path $TestDrive 'import-both.ps1'
        Set-Content -LiteralPath $runner -Value @'
param($ModuleRoot, $JiraPS, $First, $Second)
$ErrorActionPreference = 'Stop'
# Only the modules that ship with PowerShell and the stand-in, so a missing dependency fails here.
$env:PSModulePath = (Join-Path $PSHOME 'Modules') + [IO.Path]::PathSeparator + $ModuleRoot
$path = @{ JiraPS = $JiraPS; 'AtlassianPS.Configuration' = 'AtlassianPS.Configuration' }
Import-Module $path[$First]
Import-Module $path[$Second]
$registry = & (Get-Module JiraPS) { $script:ConnectionRegistry }
$connection = $registry.NewCandidate('both', 'https://jira.example.com', 'Anonymous', $null, $null, $null, $null)
$connection.SetValidationResult('Server', $null)
$null = $registry.Register($connection, $true)
if ((Get-JiraConnection -Default).GetType().FullName -ne 'AtlassianPS.JiraPS.Connection') { throw 'Wrong connection type.' }
if ([AtlassianPS.Connection].Assembly -eq $connection.GetType().Assembly) { throw 'The modules share their types.' }
'Loaded both'
'@
        $engine = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName

        $output = & $engine -NoLogo -NoProfile -NonInteractive -File $runner $TestDrive $moduleToTest $First $Second 2>&1 | Out-String

        $output.Trim() | Should -Be 'Loaded both'
    }

    It "does not import legacy server configuration during initialization" {
        $testServerConfig = Join-Path $TestDrive 'server_config'
        Set-Content -LiteralPath $testServerConfig -Value 'https://saved-config.example/'

        # Import in an isolated runspace so earlier tests cannot leave module mocks behind.
        $powerShell = [PowerShell]::Create()
        try {
            $null = $powerShell.AddScript({
                    param($modulePath, $fixturePath)
                    $script:configFile = "{0}/AtlassianPS/JiraPS/server_config" -f [Environment]::GetFolderPath('ApplicationData', 'Create')
                    $script:fixturePath = $fixturePath
                    $script:configReads = 0

                    function global:Test-Path {
                        [CmdletBinding()]
                        param([string]$Path, [string]$LiteralPath, [Alias('Type')][Microsoft.PowerShell.Commands.TestPathType]$PathType)
                        if ($Path -eq $script:configFile) { return $true }
                        Microsoft.PowerShell.Management\Test-Path @PSBoundParameters
                    }

                    function global:Get-Content {
                        [CmdletBinding()]
                        param([string]$Path, [string]$LiteralPath, [string]$Encoding, [switch]$Raw)
                        if ($Path -eq $script:configFile) {
                            $script:configReads++
                            return [IO.File]::ReadAllText($script:fixturePath)
                        }
                        Microsoft.PowerShell.Management\Get-Content @PSBoundParameters
                    }

                    Import-Module $modulePath -Force -ErrorAction Stop
                    [PSCustomObject]@{
                        LegacyCommandCount = @(Get-Command -Module JiraPS | Where-Object { $_.Name -in @('Get-JiraConfigServer', 'Set-JiraConfigServer', 'Get-JiraSession', 'New-JiraSession', 'Set-JiraSession', 'Remove-JiraSession') }).Count
                        Reads              = $script:configReads
                    }
                }).AddArgument($moduleToTest).AddArgument($testServerConfig)
            $result = $powerShell.Invoke()
            if ($powerShell.HadErrors) { throw $powerShell.Streams.Error[0] }

            $result.LegacyCommandCount | Should -Be 0
            $result.Reads | Should -Be 0
        }
        finally {
            $powerShell.Dispose()
        }
    }

    # It "module is imported with default prefix" {
    #     $prefix = Get-Metadata -Path $moduleToTest -PropertyName DefaultCommandPrefix

    #     Import-Module $moduleToTest -Force -ErrorAction Stop
    #     (Get-Command -Module JiraPS).Name | ForEach-Object {
    #         $_ | Should -Match "\-$prefix"
    #     }
    # }

    # It "module is imported with custom prefix" {
    #     $prefix = "Wiki"

    #     Import-Module $moduleToTest -Prefix $prefix -Force -ErrorAction Stop
    #     (Get-Command -Module JiraPS).Name | ForEach-Object {
    #         $_ | Should -Match "\-$prefix"
    #     }
    # }
}

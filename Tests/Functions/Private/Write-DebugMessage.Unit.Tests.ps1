#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Write-DebugMessage and Write-VerboseMessage' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:moduleToTest = Initialize-TestEnvironment

            function Invoke-TestTrace {
                [CmdletBinding( DefaultParameterSetName = 'ByName' )]
                param(
                    [Parameter( ParameterSetName = 'ByName' )]
                    [String]$ApiToken,

                    [Parameter( ParameterSetName = 'ById' )]
                    [Int]$Id
                )

                Write-DebugMessage -Cmdlet $PSCmdlet 'debug text'
                Write-VerboseMessage -Cmdlet $PSCmdlet 'verbose text'
                Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet
                Write-VerboseMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet
            }
        }

        It 'stays silent unless the caller asks for messages' {
            Invoke-TestTrace -ApiToken sentinel-token *>&1 | Should -BeNullOrEmpty
            & {
                $DebugPreference = 'Ignore'
                $VerbosePreference = 'Ignore'
                Invoke-TestTrace -ApiToken sentinel-token
            } *>&1 | Should -BeNullOrEmpty
        }

        It 'names the calling command and its parameter set on the <Stream> stream' -ForEach @(
            @{ Stream = 'debug'; Switches = @{ Debug = $true }; RecordType = [System.Management.Automation.DebugRecord] }
            @{ Stream = 'verbose'; Switches = @{ Verbose = $true }; RecordType = [System.Management.Automation.VerboseRecord] }
        ) {
            $records = @(Invoke-TestTrace -Id 7 @Switches *>&1)

            $records.Count | Should -Be 2
            $records | Should -BeOfType $RecordType
            $records[0].Message | Should -Be "[Invoke-TestTrace] $Stream text"
            $records[1].Message | Should -BeLike '`[Invoke-TestTrace`] PSBoundParameters: (parameter set ById)*    Id: 7*'
        }

        It 'redacts secrets in parameter traces' {
            $output = Invoke-TestTrace -ApiToken sentinel-token -Debug -Verbose *>&1 | Out-String

            $output | Should -Match 'ApiToken: \[REDACTED\]'
            $output | Should -Not -Match 'sentinel-token'
        }
    }
}

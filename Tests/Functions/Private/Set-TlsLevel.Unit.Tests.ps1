#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

BeforeAll {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {

    Describe 'Set-TlsLevel' -Tag Unit {
        BeforeEach {
            $script:originalProtocol = [Net.ServicePointManager]::SecurityProtocol
        }

        AfterEach {
            [Net.ServicePointManager]::SecurityProtocol = $originalProtocol
        }

        It 'restores the SystemDefault protocol setting' {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::SystemDefault

            Set-TlsLevel -Tls12
            [Net.ServicePointManager]::SecurityProtocol.HasFlag([Net.SecurityProtocolType]::Tls12) | Should -BeTrue
            Set-TlsLevel -Revert

            [Net.ServicePointManager]::SecurityProtocol | Should -Be ([Net.SecurityProtocolType]::SystemDefault)
        }
    }
}

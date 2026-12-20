#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "Set-TlsLevel" -Tag 'Unit' {
        BeforeEach {
            $script:originalProtocol = [Net.ServicePointManager]::SecurityProtocol
        }

        AfterEach {
            [Net.ServicePointManager]::SecurityProtocol = $script:originalProtocol
        }

        It "restores <protocol> after nested calls" -TestCases @(
            @{ protocol = [Net.SecurityProtocolType]::SystemDefault }
            @{ protocol = [Net.SecurityProtocolType]::Tls11 }
        ) {
            [Net.ServicePointManager]::SecurityProtocol = $protocol

            $outer = Set-TlsLevel -Tls12
            $inner = Set-TlsLevel -Tls12
            Set-TlsLevel -Revert $inner
            [Net.ServicePointManager]::SecurityProtocol | Should -Be ($protocol -bor [Net.SecurityProtocolType]::Tls12)
            Set-TlsLevel -Revert $outer

            [Net.ServicePointManager]::SecurityProtocol | Should -Be $protocol
        }
    }
}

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

    Describe 'Resolve-JiraUser' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"
        }

        It 'uses the <Deployment> identity of the command connection' -ForEach @(
            @{ Deployment = 'Cloud'; Identity = @{ AccountId = 'account-1' } }
            @{ Deployment = 'Server'; Identity = @{ Name = 'user-1' } }
        ) {
            $script:context = New-TestJiraConnection -Name nested-user -PersonalAccessToken source-secret -DeploymentType $Deployment -Username source-user
            Mock Get-JiraUser { [AtlassianPS.JiraPS.User]@{ Name = $User.Name; AccountId = $User.AccountId } }
            try {
                $result = Resolve-JiraUser -InputObject ([AtlassianPS.JiraPS.User]$Identity) -RequestContext $context

                if ($Deployment -eq 'Cloud') { $result.AccountId | Should -Be 'account-1' }
                else { $result.Name | Should -Be 'user-1' }
                Should -Invoke Get-JiraUser -Exactly 1 -ParameterFilter {
                    [Object]::ReferenceEquals($Connection, $script:context)
                }
            }
            finally {
                $context.Dispose()
            }
        }
    }
}

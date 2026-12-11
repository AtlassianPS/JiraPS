#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.2.0"; MaximumVersion = "6.999" }

Describe 'GitHub Actions workflow triggers' -Tag Unit {
    BeforeAll {
        . "$PSScriptRoot/../Helpers/TestTools.ps1"
        $script:projectRoot = Resolve-ProjectRoot
        $script:workflowRoot = Join-Path $script:projectRoot '.github/workflows'
        $script:integrationWorkflow = Get-Content (Join-Path $script:workflowRoot 'integration_tests.yml') -Raw
    }

    It 'runs integration tests weekly and on demand' {
        $script:integrationWorkflow | Should -Match 'cron:\s*"0 5 \* \* 0"'
        $script:integrationWorkflow | Should -Match 'workflow_dispatch:'
    }

    It 'retains integration diagnostics briefly and uploads container logs on demand' {
        ([regex]::Matches($script:integrationWorkflow, 'retention-days:\s+14')).Count | Should -Be 2
        ([regex]::Matches($script:integrationWorkflow, 'retention-days:\s+7')).Count | Should -Be 1
        ([regex]::Matches($script:integrationWorkflow, "failure\(\) \|\| inputs\.debug \|\| runner\.debug == '1'")).Count | Should -Be 2
    }

    It 'always verifies required suites on both integration tracks' {
        foreach ($track in @('Cloud', 'Server')) {
            $script:integrationWorkflow | Should -Match "Verify required $track integration coverage\s+if: always\(\)\s+run: ./Tools/Assert-IntegrationCoverage.ps1 -Track $track\s+shell: pwsh"
        }
    }
}

#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe "Resolve-JiraRequestContext" -Tag 'Unit' {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            function script:Invoke-ResolveJiraRequestContext {
                [CmdletBinding(SupportsPaging)]
                param(
                    [Parameter(Mandatory)]
                    [Uri]
                    $Uri,

                    [Hashtable]
                    $GetParameter = @{},

                    [ValidateRange(1, [int]::MaxValue)]
                    [int]
                    $DefaultPageSize = 25,

                    [Switch]
                    $Paging
                )

                Resolve-JiraRequestContext -RequestContext (Get-JiraConnection -Default) -Uri $Uri -GetParameter $GetParameter -DefaultPageSize $DefaultPageSize -Paging:$Paging -Cmdlet $PSCmdlet
            }
        }

        It "resolves a relative URI against the configured Jira server and applies default page size" {

            $result = Invoke-ResolveJiraRequestContext -Uri '/rest/api/2/search' -Paging

            $result.Uri.AbsoluteUri | Should -Be 'https://jira.example.com/rest/api/2/search'
            $result.PaginatedUri.AbsoluteUri | Should -Match '\?maxResults=25$'
        }

        It "merges URI query and -GetParameter with caller values taking precedence" {
            $result = Invoke-ResolveJiraRequestContext -Uri 'https://jira.example.com/rest/api/2/search?jql=fromUri&fields=summary' -GetParameter @{ jql = 'fromArg'; expand = 'names' }

            $result.Uri.Query | Should -BeNullOrEmpty
            $query = ConvertTo-ParameterHash -Uri $result.PaginatedUri
            $query.Count | Should -Be 3
            $query.jql | Should -Be 'fromArg'
            $query.fields | Should -Be 'summary'
            $result.PaginatedUri.AbsoluteUri | Should -Match 'expand=names'
            $query.ContainsKey('maxResults') | Should -BeFalse
        }

        It "keeps query names without a value and repeated query names" {
            $result = Invoke-ResolveJiraRequestContext -Uri 'https://jira.example.com/rest/api/2/search?expand&fields=summary&fields=status'

            $result.GetParameter['expand'] | Should -BeExactly ''
            $result.GetParameter['fields'] | Should -Be @('summary', 'status')
            $result.PaginatedUri.Query | Should -Match '(\?|&)expand=(&|$)'
            $result.PaginatedUri.Query | Should -Match 'fields=summary&fields=status'
        }

        It "rejects the paging value <Value> for <Key>" -ForEach @(
            @{ Key = 'maxResults'; Value = '1.5' }
            @{ Key = 'maxResults'; Value = '0x10' }
            @{ Key = 'maxResults'; Value = '0' }
            @{ Key = 'startAt'; Value = '-1' }
            @{ Key = 'startAt'; Value = @('1', '2') }
        ) {
            { Invoke-ResolveJiraRequestContext -Uri '/rest/api/2/search' -GetParameter @{ $Key = $Value } -Paging } |
                Should -Throw "*$Key must be a single valid integer*"
        }

        It "applies paging overrides from the caller cmdlet" {
            $result = Invoke-ResolveJiraRequestContext -Uri 'https://jira.example.com/rest/api/2/search' -Paging -First 5 -Skip 2

            $result.PaginatedUri.AbsoluteUri | Should -Match 'maxResults=5'
            $result.PaginatedUri.AbsoluteUri | Should -Match 'startAt=2'
        }

        It "preserves existing maxResults when -First is larger" {
            $result = Invoke-ResolveJiraRequestContext -Uri 'https://jira.example.com/rest/api/2/search?maxResults=10' -First 25

            $result.PaginatedUri.AbsoluteUri | Should -Match 'maxResults=10'
        }

        It "throws for relative URIs that do not start with '/'" {
            { Invoke-ResolveJiraRequestContext -Uri 'hello' } | Should -Throw -ExpectedMessage "*must start with one slash*"
        }

        It 'rejects absolute resources from another origin' {
            { Invoke-ResolveJiraRequestContext -Uri https://another.example.com/rest/api/2/field } | Should -Throw '*selected connection endpoint*'
        }
    }
}

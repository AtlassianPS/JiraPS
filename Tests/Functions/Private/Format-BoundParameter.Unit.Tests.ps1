#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Format-BoundParameter' -Tag Unit {
        BeforeAll {
            . "$PSScriptRoot/../../Helpers/TestTools.ps1"

            $script:moduleToTest = Initialize-TestEnvironment

            function Format-TestParameter {
                [CmdletBinding()]
                param([System.Collections.IDictionary]$Values)

                Format-BoundParameter -BoundParameters $Values -Cmdlet $PSCmdlet
            }
        }

        It 'redacts values under the sensitive name <Name>' -ForEach @(
            @{ Name = 'Credential' }
            @{ Name = 'PASSWORD' }
            @{ Name = 'ApiToken' }
            @{ Name = 'SecretValue' }
            @{ Name = 'Cookie' }
            @{ Name = 'Authorization' }
            @{ Name = 'Headers' }
            @{ Name = 'ExtraHeaders' }
            @{ Name = 'Body' }
        ) {
            $parameters = @{ $Name = 'sentinel-secret' }

            Format-TestParameter $parameters | Should -BeLike "*    ${Name}: ``[REDACTED``]"
            $parameters[$Name] | Should -Be 'sentinel-secret'
        }

        It 'redacts credentials and secure strings under ordinary names' {
            $secret = [SecureString]::new()
            $secret.AppendChar('x')
            $parameters = [Ordered]@{ First = $secret; Second = [PSCredential]::new('sentinel-user', $secret) }

            $lines = (Format-TestParameter $parameters) -split '\r?\n'

            $lines | Should -Be @('PSBoundParameters:', '    First: [REDACTED]', '    Second: [REDACTED]')
        }

        It 'lists header names and shows only plain Accept and Content-Type values' {
            $headers = [Ordered]@{
                accept         = 'application/json'
                'CONTENT-TYPE' = "text/plain; name='x'"
                Authorization  = 'sentinel-authorization'
                Keys           = 'sentinel-keys'
                Count          = 'sentinel-count'
                'Bad Name'     = 'sentinel-name-value'
                "X-Tail`n"     = 'sentinel-tail'
                7              = 'sentinel-numeric-key'
            }

            Format-TestParameter @{ Headers = $headers } | Should -BeLike (
                '*    Headers: @{accept=''application/json''; CONTENT-TYPE=''text/plain; name=''''x''''''; ' +
                'Authorization=`[REDACTED`]; Keys=`[REDACTED`]; Count=`[REDACTED`]; ' +
                '`[INVALID NAME`]=`[REDACTED`]; `[INVALID NAME`]=`[REDACTED`]; `[INVALID NAME`]=`[REDACTED`]}'
            )
            Format-TestParameter @{ Headers = [Ordered]@{ Accept = "sentinel-line`nbreak"; 'Content-Type' = 42 } } |
                Should -BeLike '*@{Accept=`[REDACTED`]; Content-Type=`[REDACTED`]}'
        }

        It 'removes user information, queries and fragments from URIs' {
            $parameters = [Ordered]@{
                Absolute        = [Uri]'https://sentinel-user:sentinel-password@example.com:8443/path%20name?token=sentinel-query#sentinel-fragment'
                Relative        = [Uri]::new('/rest/api/2/issue?token=sentinel-relative#sentinel-fragment', [UriKind]::Relative)
                NetworkRelative = [Uri]::new('//sentinel-user:sentinel-password@example.com/path?token=sentinel-query', [UriKind]::Relative)
            }

            $lines = (Format-TestParameter $parameters) -split '\r?\n'

            $lines | Select-Object -Skip 1 | Should -Be @(
                '    Absolute: https://example.com:8443/path%20name'
                '    Relative: /rest/api/2/issue'
                '    NetworkRelative: [REDACTED]'
            )
        }

        It 'shows scalars and names the type of complex objects without converting them to text' {
            $object = [PSCustomObject]@{ Value = 'sentinel-secret' }
            $object | Add-Member -MemberType ScriptMethod -Name ToString -Value { throw 'Unsafe string conversion' } -Force
            $parameters = [Ordered]@{
                Key     = 'TEST-1'
                Force   = [Switch]$false
                Method  = [Microsoft.PowerShell.Commands.WebRequestMethod]::Get
                Missing = $null
                Object  = $object
                Array   = @('sentinel-array')
            }

            $lines = (Format-TestParameter $parameters) -split '\r?\n'

            $lines | Select-Object -Skip 1 | Should -Be @(
                '    Key: TEST-1'
                '    Force: False'
                '    Method: Get'
                '    Missing: '
                '    Object: [System.Management.Automation.PSCustomObject]'
                '    Array: [System.Object[]]'
            )
        }
    }
}

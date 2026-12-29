#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/../../Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
}

InModuleScope JiraPS {
    Describe 'Protect-JiraQuery' -Tag Unit {
        It 'redacts <_>' -ForEach @(
            'Credential', 'os_password', 'nextPageToken', 'client_secret', 'Cookie', 'Authorization', 'Proxy-Authorization', 'Headers', 'Body'
            'api_key', 'apiKey', 'API-KEY', 'x-api-key', 'access_key', 'auth_key', 'private_key', 'Ocp-Apim-Subscription-Key'
            'passwd', 'passphrase', 'pwd', 'bearer', 'jwt', 'JSESSIONID', 'X-Amz-Signature', 'PAT', 'sig'
        ) {
            Protect-JiraQuery -Query "?a=1&$_=sentinel&b=2" | Should -Be "?a=1&$_=[REDACTED]&b=2"
        }

        It 'keeps the readable value of <Query>' -ForEach @(
            @{ Query = '?jql=project%20%3D%20TEST%20AND%20text%20~%20%22R%26D%20token%22'; Expected = '?jql=project = TEST AND text ~ "R&D token"' }
            @{ Query = '?jql=summary~%22a%22%20AND%20%22API%20token%22%3D1'; Expected = '?jql=summary~"a" AND "API token"=1' }
            @{ Query = '?expand=names&expand=body.storage&fields=summary,status'; Expected = '?expand=names&expand=body.storage&fields=summary,status' }
            @{ Query = '?key=TEST-1&projectKeys=TEST&author=me&accountId=5b10%3Aabc'; Expected = '?key=TEST-1&projectKeys=TEST&author=me&accountId=5b10:abc' }
            @{ Query = '?path=a&assignee=me%40example.com&url=https%3A%2F%2Fexample.com%2F%3Fpath%3Da'; Expected = '?path=a&assignee=me@example.com&url=https://example.com/?path=a' }
            @{ Query = '?query=100%2525&empty='; Expected = '?query=100%25&empty=' }
            @{ Query = '?query=%F0%9F%98%80%20%C3%BC'; Expected = "?query=$([char]::ConvertFromUtf32(0x1F600)) $([char]0xFC)" }
            @{ Query = '?'; Expected = '' }
            @{ Query = ''; Expected = '' }
        ) {
            Protect-JiraQuery -Query $Query | Should -BeExactly $Expected
        }

        It 'redacts the value of the encoded query <Query>' -ForEach @(
            @{ Query = '?api%5Fkey=sentinel'; Expected = '?api_key=[REDACTED]' }
            @{ Query = '?api%255Fkey=sentinel'; Expected = '?api_key=[REDACTED]' }
            @{ Query = '?%70%61%73%73word=sentinel'; Expected = '?password=[REDACTED]' }
            @{ Query = '?password%26x=sentinel'; Expected = '?password&x=[REDACTED]' }
            @{ Query = '?api_key%3Dsentinel='; Expected = '?api_key=[REDACTED]' }
            @{ Query = '?api_key=sentinel%26sentinel=sentinel'; Expected = '?api_key=[REDACTED]' }
            @{ Query = '?api_key=sentinel&api_key=&API_KEY=sentinel'; Expected = '?api_key=[REDACTED]&api_key=[REDACTED]&API_KEY=[REDACTED]' }
            @{ Query = '?v=api_key%3Dsentinel'; Expected = '?v=[REDACTED]' }
            @{ Query = '?filterName=%40%7BAccountId%3Da%3B%20API%20Token%3Dsentinel%7D'; Expected = '?filterName=[REDACTED]' }
            @{ Query = '?globalId=https%3A%2F%2Fexample.com%2F%3Faccess_token%3Dsentinel'; Expected = '?globalId=[REDACTED]' }
            @{ Query = '?globalId=https%3A%2F%2Fexample.com%2Fdoc%3Fsv%3D1%26sig%3Dsentinel'; Expected = '?globalId=[REDACTED]' }
            @{ Query = '?globalId=https%3A%2F%2Falice%3Asentinel%40example.com%2Fdoc'; Expected = '?globalId=[REDACTED]' }
            @{ Query = '?globalId=https%3A%2F%2Falice%3Ap%2Bsentinel%40example.com%2Fdoc'; Expected = '?globalId=[REDACTED]' }
            @{ Query = '?globalId=https%3A%2F%2Falice%3Ap%252F%250Asentinel%40example.com%2Fdoc'; Expected = '?globalId=[REDACTED]' }
            @{ Query = '?globalId=%2F%2Falice%3Asentinel%40example.com%2Fdoc'; Expected = '?globalId=[REDACTED]' }
            @{ Query = '?jql=project%253DTEST%2526api_key%253Dsentinel&maxResults=5'; Expected = '?jql=[REDACTED]&maxResults=5' }
        ) {
            Protect-JiraQuery -Query $Query | Should -BeExactly $Expected
        }

        It 'keeps the trace on one line without control or formatting characters' {
            $result = Protect-JiraQuery -Query '?jql=a%0D%0ADEBUG%3A%20forged%1B%5B31m%C2%85%E2%80%A8%E2%80%AE%00z&b%0Ac=1'

            $result | Should -BeExactly '?jql=a  DEBUG: forged [31m    z&b c=1'
        }

        It 'redacts uppercase names in a Turkish culture' {
            $previousCulture = [Threading.Thread]::CurrentThread.CurrentCulture
            try {
                [Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
                $result = Protect-JiraQuery -Query '?API_KEY=sentinel&CREDENTIAL=sentinel&AUTHORIZATION=sentinel'
            }
            finally { [Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture }

            $result | Should -BeExactly '?API_KEY=[REDACTED]&CREDENTIAL=[REDACTED]&AUTHORIZATION=[REDACTED]'
        }
    }
}

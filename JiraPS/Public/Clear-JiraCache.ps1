function Clear-JiraCache {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('All', 'Fields', 'IssueTypes', 'IssueLinkTypes', 'Priorities', 'Statuses', 'ServerInfo')]
        [string]$Type = 'All'
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage "Function started"
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        if (-not $script:JiraCache) {
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage "No cache to clear"
            return
        }

        if ($Type -eq 'All') {
            $count = $script:JiraCache.Count
            $script:JiraCache = @{}
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage "Cleared all $count cached items"
        }
        else {
            $keysToRemove = @($script:JiraCache.Keys | Where-Object { $_ -like "*:${Type}" })
            foreach ($key in $keysToRemove) {
                $script:JiraCache.Remove($key)
            }
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage "Cleared $($keysToRemove.Count) cached items for type '$Type'"
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage "Function complete"
    }
}

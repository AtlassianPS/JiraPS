function Clear-JiraCache {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('All', 'Fields', 'IssueTypes', 'IssueLinkTypes', 'Priorities', 'Statuses', 'ServerInfo')]
        [string]$Type = 'All'
    )

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        if (-not $script:JiraCache) {
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "No cache to clear"
            return
        }

        if ($Type -eq 'All') {
            $count = $script:JiraCache.Count
            $script:JiraCache = @{}
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Cleared all $count cached items"
        }
        else {
            $keysToRemove = @($script:JiraCache.Keys | Where-Object { $_ -like "*:${Type}" })
            foreach ($key in $keysToRemove) {
                $script:JiraCache.Remove($key)
            }
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Cleared $($keysToRemove.Count) cached items for type '$Type'"
        }
    }
}

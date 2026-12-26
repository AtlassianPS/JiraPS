function Clear-JiraCache {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('All', 'Fields', 'IssueTypes', 'IssueLinkTypes', 'Priorities', 'Statuses', 'ServerInfo')]
        [string]$Type = 'All'
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"
    }

    process {
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        if (-not $script:JiraCache) {
            Write-VerboseMessage -Cmdlet $PSCmdlet "No cache to clear"
            return
        }

        if ($Type -eq 'All') {
            $count = $script:JiraCache.Count
            $script:JiraCache = @{}
            Write-VerboseMessage -Cmdlet $PSCmdlet "Cleared all $count cached items"
        }
        else {
            $keysToRemove = @($script:JiraCache.Keys | Where-Object { $_ -like "*:${Type}" })
            foreach ($key in $keysToRemove) {
                $script:JiraCache.Remove($key)
            }
            Write-VerboseMessage -Cmdlet $PSCmdlet "Cleared $($keysToRemove.Count) cached items for type '$Type'"
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function complete"
    }
}

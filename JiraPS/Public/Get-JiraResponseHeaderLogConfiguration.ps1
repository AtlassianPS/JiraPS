function Get-JiraResponseHeaderLogConfiguration {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param()

    begin {
        Write-AtlassianVerboseMessage "Function started"
    }

    end {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        $script:JiraResponseHeaderLogConfiguration

        Write-AtlassianVerboseMessage "Complete"
    }
}

function Get-JiraGroup {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding()]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNullOrEmpty()]
        [Alias('Name')]
        [String[]]
        $GroupName,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext

        $cloudResourceUri = "/rest/api/2/group/bulk"
        $serverResourceUri = "/rest/api/2/group/member"
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        # A piped group binds only its name, so check the piped object itself.
        if ($null -ne $_) { Confirm-JiraObjectOrigin -InputObject $_ -RequestContext $RequestContext }

        foreach ($group in $GroupName) {
            AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$group]"
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$group [$group]"

            if ($isCloud) {
                $parameter = @{
                    Uri          = $cloudResourceUri
                    Method       = "GET"
                    GetParameter = @{ groupName = $group }
                    Paging       = $true
                }

                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                $result = @($result | Where-Object { $_.name -eq $group })

                if ($result.Count -ne 1) {
                    $message = "Jira did not return exactly one canonical group for '$group'."
                    WriteError -Cmdlet $PSCmdlet -ExceptionType 'System.Management.Automation.ItemNotFoundException' -Message $message -TargetObject $group -ErrorId 'GroupNotFound' -Category ObjectNotFound
                    continue
                }

                $groupResult = Resolve-JiraGroupPayload -InputObject $result[0] -RequestedGroupName $group
            }
            else {
                $parameter = @{
                    Uri          = $serverResourceUri
                    Method       = "GET"
                    GetParameter = @{
                        groupname  = $group
                        maxResults = 1
                    }
                }

                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                $result = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                if (-not $result) {
                    $message = "Jira did not return a canonical group payload for '$group'."
                    WriteError -Cmdlet $PSCmdlet -ExceptionType 'System.Management.Automation.ItemNotFoundException' -Message $message -TargetObject $group -ErrorId 'GroupNotFound' -Category ObjectNotFound
                    continue
                }

                $groupResult = Resolve-JiraGroupPayload -InputObject $result -RequestedGroupName $group
            }

            Write-Output (ConvertTo-JiraGroup -InputObject $groupResult -SourceUri (Get-JiraSourceUri -RequestContext $RequestContext))
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

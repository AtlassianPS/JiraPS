function Invoke-JiraIssueTransition {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess, DefaultParameterSetName = 'AssignToUser' )]
    param(
        [Parameter( Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [Parameter( Mandatory )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.TransitionTransformation()]
        [AtlassianPS.JiraPS.Transition]
        $Transition,

        [PSCustomObject]
        $Fields,

        [Parameter( ParameterSetName = 'AssignToUser' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.UserTransformation()]
        [AtlassianPS.JiraPS.User]
        $Assignee,

        [Parameter( ParameterSetName = 'Unassign' )]
        [Switch]
        $Unassign,

        [String]
        $Comment,

        [TimeSpan]
        $TimeSpent,

        [Parameter()]
        [Switch]
        $Passthru,

        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext

        # Resolve the assignee once; -Assignee / -Unassign do not vary across piped issues.
        if ($Unassign) {
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "-Unassign passed. Issue will be unassigned."
            $assigneeString = $null
            $validAssignee = $true
        }
        elseif ($PSCmdlet.MyInvocation.BoundParameters.ContainsKey("Assignee")) {
            if ($assigneeObj = Resolve-JiraUser -InputObject $Assignee -RequestContext $RequestContext) {
                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "User found (name=[$($assigneeObj.Name)],RestUrl=[$($assigneeObj.RestUrl)])"
                $validAssignee = $true
            }
            else {
                $exception = ([System.ArgumentException]"Invalid value for Parameter")
                $errorId = 'ParameterValue.InvalidAssignee'
                $errorCategory = 'InvalidArgument'
                $errorTarget = $Assignee
                $errorItem = New-Object -TypeName System.Management.Automation.ErrorRecord $exception, $errorId, $errorCategory, $errorTarget
                $errorItem.ErrorDetails = "Unable to validate Jira user [$Assignee]. Use Get-JiraUser for more details."
                ThrowError -ErrorRecord $errorItem
            }
        }

        if ($validAssignee) {
            $assigneeBody = Resolve-JiraUserPayload -UserObject $assigneeObj -UserString $assigneeString -IsCloud $isCloud
        }
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters (Protect-JiraUserContent -BoundParameters $PSBoundParameters -Name Comment) -Cmdlet $PSCmdlet

        # A transition has no URL of its own, but its target status does.
        if ($Transition.ResultStatus) { Confirm-JiraObjectOrigin -InputObject $Transition.ResultStatus -RequestContext $RequestContext }

        # Find the proper object for the Issue
        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext

        $transitionId = $Transition.Id
        if ($null -eq $transitionId -and $Transition.Name) {
            $matchingTransitions = @($issueObj.Transition | Where-Object -FilterScript { $_.Name -eq $Transition.Name })
            if ($matchingTransitions.Count -eq 1) { $transitionId = $matchingTransitions[0].Id }
        }

        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Checking that the issue can perform the given transition"
        if ($null -eq $transitionId -or ($issueObj.Transition.Id) -notcontains $transitionId) {
            $errorItem = [System.Management.Automation.ErrorRecord]::new(
                [System.ArgumentException]::new('Invalid value for Parameter'),
                'ParameterValue.InvalidTransition',
                [System.Management.Automation.ErrorCategory]::InvalidArgument,
                $Issue
            )

            $requestedTransition = if ($null -ne $transitionId) { $transitionId }
            else { $Transition.Name }
            $errorItem.ErrorDetails = "The specified Jira issue cannot perform transition [$requestedTransition]. Check the issue's Transition property and provide a transition valid for its current state."
            ThrowError -ErrorRecord $errorItem
        }

        $issueRestUrl = ConvertTo-JiraRestApiV3Url -Url $issueObj.RestUrl -IsCloud $isCloud

        $requestBody = @{
            'transition' = @{
                'id' = $transitionId
            }
        }

        if ($validAssignee) {
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Updating Assignee"
            $requestBody += @{
                'fields' = @{
                    'assignee' = $assigneeBody
                }
            }
        }

        $requestBody += @{
            'update' = @{}
        }

        if ($Fields) {

            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Resolving `$Fields against transition screen metadata"

            # Fetch this transition's screen fields: the authoritative source for which
            # fields appear on a given transition screen. Falls back to the global field
            # list for fields absent from the transition metadata (e.g. when the
            # transition has no screen, or the transition metadata fetch fails).
            $transitionMeta = $null
            try {
                $transitionMetaParam = @{
                    URI          = "{0}/transitions" -f $issueRestUrl
                    Method       = "GET"
                    GetParameter = @{ expand = "transitions.fields"; transitionId = "$transitionId" }
                }
                $transitionMeta = (Invoke-JiraRequest -RequestContext $RequestContext @transitionMetaParam -Debug:$false).transitions |
                    Where-Object { "$($_.id)" -eq "$transitionId" } |
                    Select-Object -First 1
            }
            catch {
                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Transition metadata unavailable for transition [$transitionId]: $_"
            }

            $scopedMeta = if (
                $transitionMeta -and
                $transitionMeta.fields -and
                $transitionMeta.fields.PSObject.Properties.Name.Count -gt 0
            ) {
                ConvertTo-JiraEditMetaField -InputObject $transitionMeta
            }
            else { @() }

            foreach ($assignment in ConvertTo-JiraFieldAssignment `
                    -Fields $Fields `
                    -ScopedMeta $scopedMeta `
                    -IsCloud $isCloud `
                    -ScopedContext 'transition metadata' `
                    -FallbackFieldFetcher { Get-JiraField -Connection $RequestContext -ErrorAction Stop -Debug:$false }) {
                $requestBody.update.$($assignment.Id) = @(
                    @{
                        'set' = $assignment.Value
                    }
                )
            }
        }

        if ($Comment) {
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Adding comment"
            $requestBody.update.comment += , @{
                'add' = @{
                    'body' = Resolve-JiraTextFieldPayload -Text $Comment -IsCloud $isCloud
                }
            }
        }

        if ($PSBoundParameters.ContainsKey('TimeSpent')) {
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Adding worklog"
            $dateStarted = [DateTime]::new((Get-Date).Ticks, 'Local')
            $requestBody.update.worklog += , @{
                'add' = @{
                    'started'   = $dateStarted.ToString("o") -replace "\.(\d{3})\d*([\+\-]\d{2}):", ".`$1`$2"
                    'timeSpent' = $TimeSpent.TotalMinutes.ToString([System.Globalization.CultureInfo]::InvariantCulture) + 'm'
                }
            }
        }

        $parameter = @{
            URI    = "{0}/transitions" -f $issueRestUrl
            Method = "POST"
            Body   = ConvertTo-Json -InputObject $requestBody -Depth 20
        }
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
        if ($PSCmdlet.ShouldProcess("$($issueObj.Key) on connection '$($RequestContext.Name)'", "Transition issue to $transitionId")) {
            $null = Invoke-JiraRequest -RequestContext $RequestContext @parameter -ErrorAction Stop
            if ($Passthru) { Get-JiraIssue -Connection $RequestContext $issueObj }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

function Remove-JiraIssueAttachment {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( ConfirmImpact = 'High', SupportsShouldProcess, DefaultParameterSetName = 'byId' )]
    param(
        [Parameter( Position = 0, Mandatory, ValueFromPipeline, ParameterSetName = 'byId' )]
        [ValidateNotNullOrEmpty()]
        [Alias('Id', 'AttachmentId')]
        [AtlassianPS.JiraPS.Attachment[]]
        $Attachment,

        [Parameter( Mandatory, Position = 0, ValueFromPipelineByPropertyName, ParameterSetName = 'byIssue' )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [Parameter( ParameterSetName = 'byIssue' )]
        [String[]]
        $FileName,

        [Parameter()]
        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]
        $Connection
    )

    begin {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/attachment/{0}"
    }

    process {
        Write-DebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        Write-DebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        # A piped issue binds only its Key, so check the piped object's own URL.
        if ($null -ne $_) { Confirm-JiraObjectOrigin -InputObject $_ -RequestContext $RequestContext }

        switch ($PsCmdlet.ParameterSetName) {
            "byId" {
                foreach ($item in $Attachment) {
                    $_id = 0L
                    if (-not [long]::TryParse($item.Id, [ref]$_id) -or $_id -le 0) { throw 'Attachment requires a positive numeric attachment ID.' }
                    Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext
                    Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$_id]"
                    Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$_id [$_id]"

                    $parameter = @{
                        URI    = $resourceURi -f $_id
                        Method = "DELETE"
                    }
                    Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    if ($PSCmdlet.ShouldProcess("$_id on connection '$($RequestContext.Name)'", "Removing an attachment")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
                }
            }
            "byIssue" {
                Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$Issue]"
                Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$Issue [$Issue]"

                # Find the proper object for the Issue
                $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext
                $attachments = Get-JiraIssueAttachment -Issue $IssueObj -Connection $RequestContext -ErrorAction Stop

                if ($FileName) {
                    $_attachments = @()
                    foreach ($file in $FileName) {
                        $_attachments += $attachments | Where-Object { $_.FileName -like $file }
                    }
                    $attachments = $_attachments
                }

                foreach ($attachment in $attachments) {
                    Write-VerboseMessage -Cmdlet $PSCmdlet "Processing [$attachment]"
                    Write-DebugMessage -Cmdlet $PSCmdlet "Processing `$attachment [$attachment]"

                    $parameter = @{
                        URI    = $resourceURi -f $attachment.Id
                        Method = "DELETE"
                    }
                    Write-DebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    if ($PSCmdlet.ShouldProcess("$($issueObj.Key) on connection '$($RequestContext.Name)'", "Removing attachment '$($attachment.FileName)'")) {
                        Invoke-JiraRequest -RequestContext $RequestContext @parameter
                    }
                }
            }
        }
    }

    end {
        Write-VerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

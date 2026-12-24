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
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "/rest/api/2/attachment/{0}"
    }

    process {
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "ParameterSetName: $($PsCmdlet.ParameterSetName)"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet

        # A piped issue binds only its Key, so check the piped object's own URL.
        if ($null -ne $_) { Confirm-JiraObjectOrigin -InputObject $_ -RequestContext $RequestContext }

        switch ($PsCmdlet.ParameterSetName) {
            "byId" {
                foreach ($item in $Attachment) {
                    $_id = 0L
                    if (-not [long]::TryParse($item.Id, [ref]$_id) -or $_id -le 0) { throw 'Attachment requires a positive numeric attachment ID.' }
                    Confirm-JiraObjectOrigin -InputObject $item -RequestContext $RequestContext
                    AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$_id]"
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$_id [$_id]"

                    $parameter = @{
                        URI    = $resourceURi -f $_id
                        Method = "DELETE"
                    }
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    if ($PSCmdlet.ShouldProcess("$_id on connection '$($RequestContext.Name)'", "Removing an attachment")) { Invoke-JiraRequest -RequestContext $RequestContext @parameter }
                }
            }
            "byIssue" {
                AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$Issue]"
                AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$Issue [$Issue]"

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
                    AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Processing [$attachment]"
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Processing `$attachment [$attachment]"

                    $parameter = @{
                        URI    = $resourceURi -f $attachment.Id
                        Method = "DELETE"
                    }
                    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Invoking JiraMethod with `$parameter"
                    if ($PSCmdlet.ShouldProcess("$($issueObj.Key) on connection '$($RequestContext.Name)'", "Removing attachment '$($attachment.FileName)'")) {
                        Invoke-JiraRequest -RequestContext $RequestContext @parameter
                    }
                }
            }
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

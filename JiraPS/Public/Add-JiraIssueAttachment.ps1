function Add-JiraIssueAttachment {
    # .ExternalHelp ..\JiraPS-help.xml
    [CmdletBinding( SupportsShouldProcess )]
    param(
        [Parameter( Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [Alias('Key')]
        [AtlassianPS.JiraPS.Issue]
        $Issue,

        [Parameter( Mandatory, Position = 1, ValueFromPipeline, ValueFromPipelineByPropertyName )]
        [ValidateScript(
            {
                if (-not (Test-Path $_ -PathType Leaf)) {
                    $exception = ([System.ArgumentException]"File not found") #fix code highlighting]
                    $errorId = 'ParameterValue.FileNotFound'
                    $errorCategory = 'ObjectNotFound'
                    $errorTarget = $_
                    $errorItem = New-Object -TypeName System.Management.Automation.ErrorRecord $exception, $errorId, $errorCategory, $errorTarget
                    $errorItem.ErrorDetails = "No file could be found with the provided path '$_'."
                    $PSCmdlet.ThrowTerminatingError($errorItem)
                }
                else { return $true }
            }
        )]
        [Alias('InFile', 'FullName', 'Path')]
        [String[]]
        $FilePath,

        [Parameter()]
        [Switch]
        $PassThru,

        [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
        [Object]$Connection
    )

    begin {
        Write-AtlassianVerboseMessage "Function started"

        $RequestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

        $resourceURi = "{0}/attachments"
    }

    process {
        Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters

        $issueObj = Resolve-JiraIssueObject -InputObject $Issue -RequestContext $RequestContext
        Write-AtlassianVerboseMessage "Processing [$(Get-JiraIdentifier $issueObj)]"

        foreach ($file in $FilePath) {
            $file = Resolve-FilePath -Path $file
            Write-AtlassianVerboseMessage "Processing [$file]"

            $fileName = Split-Path -Path $file -Leaf

            $headers = @{
                'X-Atlassian-Token' = 'nocheck'
            }

            $parameter = @{
                URI     = $resourceURi -f $issueObj.RestURL
                Method  = "POST"
                InFile  = $file
                Headers = $headers
            }
            if ($PSCmdlet.ShouldProcess("$($issueObj.Key) on connection '$($RequestContext.Name)'", "Adding attachment '$($fileName)'.")) {
                $rawResult = Invoke-JiraRequest -RequestContext $RequestContext @parameter

                if ($PassThru) { Write-Output (ConvertTo-JiraAttachment -InputObject $rawResult) }
            }
        }
    }

    end {
        Write-AtlassianVerboseMessage "Complete"
    }
}

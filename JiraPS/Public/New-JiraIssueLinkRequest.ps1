function New-JiraIssueLinkRequest {
    # .ExternalHelp ..\JiraPS-help.xml
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        "PSUseShouldProcessForStateChangingFunctions",
        "",
        Justification = "Builds and returns a local request DTO without side effects."
    )]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [Alias('Type')]
        [AtlassianPS.JiraPS.IssueLinkTypeTransformation()]
        [AtlassianPS.JiraPS.IssueLinkType]
        $LinkType,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [Alias('InwardIssue')]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [AtlassianPS.JiraPS.Issue]
        $FromIssue,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [Alias('OutwardIssue')]
        [AtlassianPS.JiraPS.IssueTransformation()]
        [AtlassianPS.JiraPS.Issue]
        $ToIssue
    )

    begin {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Function started"
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters -Cmdlet $PSCmdlet
    }

    process {
        $typeRef = [AtlassianPS.JiraPS.IssueLinkTypeRef]@{ RestUrl = $LinkType.RestUrl }
        if ($LinkType.Name) { $typeRef.Name = $LinkType.Name }
        if ($LinkType.Id) { $typeRef.Id = $LinkType.Id }

        if (-not $typeRef.Name -and -not $typeRef.Id) {
            ThrowError `
                -ExceptionType "System.ArgumentException" `
                -Message "The link type must include either a Name or an Id." `
                -ErrorId 'ParameterProperties.Incomplete' `
                -Category InvalidArgument `
                -TargetObject $LinkType `
                -Cmdlet $PSCmdlet
        }

        $inwardRef = [AtlassianPS.JiraPS.LinkedIssueRef]@{
            RestUrl = if ($FromIssue.RestUrl) { $FromIssue.RestUrl } else { $FromIssue.SourceUri }
        }
        if ($FromIssue.Key) { $inwardRef.Key = $FromIssue.Key }
        if ($FromIssue.Id) { $inwardRef.Id = $FromIssue.Id }
        if (-not $inwardRef.Key -and -not $inwardRef.Id) {
            ThrowError `
                -ExceptionType "System.ArgumentException" `
                -Message "The from issue must include either a Key or an Id." `
                -ErrorId 'ParameterProperties.Incomplete' `
                -Category InvalidArgument `
                -TargetObject $FromIssue `
                -Cmdlet $PSCmdlet
        }

        $outwardRef = [AtlassianPS.JiraPS.LinkedIssueRef]@{
            RestUrl = if ($ToIssue.RestUrl) { $ToIssue.RestUrl } else { $ToIssue.SourceUri }
        }
        if ($ToIssue.Key) { $outwardRef.Key = $ToIssue.Key }
        if ($ToIssue.Id) { $outwardRef.Id = $ToIssue.Id }
        if (-not $outwardRef.Key -and -not $outwardRef.Id) {
            ThrowError `
                -ExceptionType "System.ArgumentException" `
                -Message "The to issue must include either a Key or an Id." `
                -ErrorId 'ParameterProperties.Incomplete' `
                -Category InvalidArgument `
                -TargetObject $ToIssue `
                -Cmdlet $PSCmdlet
        }

        [AtlassianPS.JiraPS.IssueLinkCreateRequest]@{
            Type         = $typeRef
            InwardIssue  = $inwardRef
            OutwardIssue = $outwardRef
        }
    }

    end {
        AtlassianPS.Configuration\Write-AtlassianVerboseMessage -Cmdlet $PSCmdlet "Complete"
    }
}

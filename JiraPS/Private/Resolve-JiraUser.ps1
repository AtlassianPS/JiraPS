function Resolve-JiraUser {
    <#
    .SYNOPSIS
        Resolve a typed user by its deployment-specific identity without implicit search.
    #>
    [CmdletBinding()]
    [OutputType([AtlassianPS.JiraPS.User])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidateNotNull()]
        [AtlassianPS.JiraPS.UserTransformation()]
        [AtlassianPS.JiraPS.User]$InputObject,

        [Parameter(Mandatory)]
        [AtlassianPS.JiraPS.Connection]$RequestContext
    )

    process {
        Confirm-JiraObjectOrigin -InputObject $InputObject -RequestContext $RequestContext
        $isCloud = Test-JiraCloudServer -RequestContext $RequestContext
        $identifier = if ($isCloud) { $InputObject.AccountId } else { $InputObject.Name }
        if ($InputObject.RestUrl -and $identifier) { return $InputObject }
        Get-JiraUser -User $InputObject -Connection $RequestContext -ErrorAction Stop
    }
}

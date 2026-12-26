#region Dependencies
if (!("System.Web.HttpUtility" -as [Type])) { Add-Type -AssemblyName "System.Web" }
if (!("System.Net.Http.HttpRequestException" -as [Type])) { Add-Type -AssemblyName "System.Net.Http" }
if (!("System.Net.Http" -as [Type])) { Add-Type -Assembly System.Net.Http }

# Strongly-typed POCOs for the most-used JiraPS domain objects.
# Compiled once per session; the type-presence guard keeps re-imports cheap.
$requiredJiraTypes = @(
    'AtlassianPS.JiraPS.IssueHistoryEntry'
    'AtlassianPS.JiraPS.FieldSchema'
    'AtlassianPS.JiraPS.Attachment'
    'AtlassianPS.JiraPS.Issue'
    'AtlassianPS.JiraPS.Status'
    'AtlassianPS.JiraPS.VersionTransformationAttribute'
    'AtlassianPS.JiraPS.ConnectionRegistry'
)

$loadedJiraTypes = @($requiredJiraTypes | Where-Object { $_ -as [Type] })
if ($loadedJiraTypes.Count -eq 0) {
    $typesPath = Join-Path $PSScriptRoot 'Types'
    if (Test-Path -LiteralPath $typesPath) {
        $typeFiles = Get-ChildItem -Path $typesPath -Filter '*.cs' -File | Sort-Object -Property Name
        # WebRequestSession is not in a default reference, and naming one reference in PowerShell 7 drops all the defaults.
        $typeReferences = @('System.Management.Automation', 'Microsoft.PowerShell.Commands.Utility')
        if ($PSVersionTable.PSEdition -eq 'Core') {
            $typeReferences += 'System.Collections', 'System.Linq.Expressions', 'System.Net.Primitives', 'System.Text.RegularExpressions', 'System.Threading'
        }
        if ($typeFiles) { Add-Type -Path $typeFiles.FullName -ReferencedAssemblies $typeReferences -ErrorAction Stop }
    }
}
elseif ($loadedJiraTypes.Count -lt $requiredJiraTypes.Count) {
    $missingJiraTypes = @($requiredJiraTypes | Where-Object { -not ($_ -as [Type]) })
    throw "A previous JiraPS type assembly is already loaded in this PowerShell session and is missing required types: $($missingJiraTypes -join ', '). Start a fresh PowerShell session before importing this JiraPS version."
}
#endregion Dependencies

#region Configuration
$script:DefaultContentType = "application/json; charset=utf-8"
$script:DefaultPageSize = 25
$script:DefaultHeaders = @{
    "Accept-Charset" = "utf-8"
    "Accept"         = "application/json"
}
$script:JiraResponseHeaderLogConfiguration = $null
$script:PagingContainers = @(
    "comments"
    "dashboards"
    "fields"
    "groups"
    "issues"
    "values"
    "worklogs"
)

$script:ConnectionRegistry = [AtlassianPS.JiraPS.ConnectionRegistry]::new()
$ExecutionContext.SessionState.Module.OnRemove = { $script:ConnectionRegistry.Dispose() }
#endregion Configuration

#region LoadFunctions
$PublicFunctions = @( Get-ChildItem -Path "$PSScriptRoot/Public/*.ps1" -ErrorAction SilentlyContinue )
$PrivateFunctions = @( Get-ChildItem -Path "$PSScriptRoot/Private/*.ps1" -ErrorAction SilentlyContinue )

# Dot source the functions
foreach ($file in @($PublicFunctions + $PrivateFunctions)) {
    try {
        . $file.FullName
    }
    catch {
        $exception = ([System.ArgumentException]"Function not found")
        $errorId = "Load.Function"
        $errorCategory = 'ObjectNotFound'
        $errorTarget = $file
        $errorItem = New-Object -TypeName System.Management.Automation.ErrorRecord $exception, $errorId, $errorCategory, $errorTarget
        $errorItem.ErrorDetails = "Failed to import function $($file.BaseName)"
        throw $errorItem
    }
}

# Restrict exports to the Public/ surface even when the manifest carries the
# default `FunctionsToExport = '*'` (the build task rewrites that to an
# explicit list when packaging Release/, but source-mode imports rely on
# this guard). Private/ functions stay reachable via InModuleScope, &-call
# operator from within the module, etc.
Export-ModuleMember -Function $PublicFunctions.BaseName
#endregion LoadFunctions

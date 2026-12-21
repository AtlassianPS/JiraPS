#region Dependencies
$loadedConfiguration = @(Get-Module AtlassianPS.Configuration -All)
if (-not $loadedConfiguration.Count -or @($loadedConfiguration | Where-Object { $_.Version -lt [Version]'0.3.0' -or $_.Version.Major -ne 0 }).Count) {
    throw 'JiraPS requires AtlassianPS.Configuration >=0.3.0 within major 0. Start a fresh process with a compatible dependency.'
}
$missingConfigurationTypes = @('AtlassianPS.ConnectionRegistry', 'AtlassianPS.EndpointTransformationAttribute' | Where-Object { -not ($_ -as [Type]) })
$connectionType = 'AtlassianPS.Connection' -as [Type]
if (-not $connectionType -or -not $connectionType.GetMethod('GetRequestHeaders', [Type[]]@([Uri]))) {
    $missingConfigurationTypes += 'AtlassianPS.Connection.GetRequestHeaders'
}
if ($missingConfigurationTypes.Count) {
    throw "AtlassianPS.Configuration $($loadedConfiguration[0].Version) is loaded from '$($loadedConfiguration[0].ModuleBase)' but has no $($missingConfigurationTypes -join ' or '), which JiraPS requires. Earlier 0.3.0 prereleases lack it. Update AtlassianPS.Configuration, then import JiraPS in a fresh PowerShell process."
}
if ('AtlassianPS.JiraPS.Session' -as [Type]) {
    throw 'JiraPS v2 session types are already loaded. Use a fresh PowerShell process for this v3 connection candidate.'
}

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
    'AtlassianPS.JiraPS.ConnectionNameCompleter'
)

$loadedJiraTypes = @($requiredJiraTypes | Where-Object { $_ -as [Type] })
if ($loadedJiraTypes.Count -eq 0) {
    $typesPath = Join-Path $PSScriptRoot 'Types'
    if (Test-Path -LiteralPath $typesPath) {
        $typeFiles = Get-ChildItem -Path $typesPath -Filter '*.cs' -File | Sort-Object -Property Name
        if ($typeFiles) { Add-Type -Path $typeFiles.FullName -ErrorAction Stop }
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

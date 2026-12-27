function ConvertTo-JiraFieldAssignment {
    <#
    .SYNOPSIS
        Converts a -Fields hashtable into resolved Jira field assignments.
    .DESCRIPTION
        Reuses scoped metadata first, then lazily fetches the global field
        catalogue only if at least one key is absent from the scoped metadata.
        Returns normalized assignment objects so callers can keep their own
        payload-writing logic.
    #>
    [CmdletBinding()]
    [OutputType([PSObject[]])]
    param(
        [Parameter(Mandatory)]
        [object]$Fields,

        [AllowNull()]
        [object[]]$ScopedMeta = @(),

        [Parameter(Mandatory)]
        [bool]$IsCloud,

        [string]$ScopedContext = 'scoped metadata',

        [scriptblock]$FallbackFieldFetcher
    )

    $scopedFieldsById = if ($ScopedMeta) { $ScopedMeta | Group-Object -Property Id -AsHashTable -AsString } else { @{} }
    $scopedFieldsByName = if ($ScopedMeta) { $ScopedMeta | Group-Object -Property Name -AsHashTable -AsString }
    else { @{} }

    $fallbackFieldsById = $null
    $fallbackFieldsByName = $null

    AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Resolving `$Fields"

    foreach ($_key in $Fields.Keys) {
        $name = $_key
        $value = $Fields.$_key
        AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "Attempting to identify field (name=[$name])"

        if (
            -not $scopedFieldsById.ContainsKey($name) -and
            -not $scopedFieldsById.ContainsKey("customfield_$name") -and
            -not $scopedFieldsByName.ContainsKey($name) -and
            $null -eq $fallbackFieldsById
        ) {
            AtlassianPS.Configuration\Write-AtlassianDebugMessage -Cmdlet $PSCmdlet "[$name] not in $ScopedContext; fetching global field list as fallback"
            $fb = if ($FallbackFieldFetcher) { & $FallbackFieldFetcher } else { @() }
            $fallbackFieldsById = if ($fb) { $fb | Group-Object -Property Id -AsHashTable -AsString } else { @{} }
            $fallbackFieldsByName = if ($fb) { $fb | Group-Object -Property Name -AsHashTable -AsString } else { @{} }
        }

        $fallbackByIdForResolve = if ($null -ne $fallbackFieldsById) { $fallbackFieldsById } else { @{} }
        $fallbackByNameForResolve = if ($null -ne $fallbackFieldsById) { $fallbackFieldsByName } else { @{} }

        $field = Resolve-JiraField `
            -Name $name `
            -ScopedById $scopedFieldsById `
            -ScopedByName $scopedFieldsByName `
            -FallbackById $fallbackByIdForResolve `
            -FallbackByName $fallbackByNameForResolve

        if ($IsCloud -and ($value -is [string]) -and (Test-JiraRichTextField -Field $field)) {
            $value = Resolve-JiraTextFieldPayload -Text $value -IsCloud $true
        }

        [PSCustomObject]@{
            InputName = $name
            Field     = $field
            Id        = [string]$field.Id
            Value     = $value
        }
    }
}

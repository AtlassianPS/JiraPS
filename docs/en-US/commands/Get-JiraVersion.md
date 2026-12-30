---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/Get-JiraVersion/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/Get-JiraVersion/
---

# Get-JiraVersion

## SYNOPSIS

Gets Jira versions by ID or lists versions in one or more projects.

## SYNTAX

### Version (Default)

```powershell
Get-JiraVersion [-Version] <AtlassianPS.JiraPS.Version[]> [-PageSize <int>] [-Connection <Object>]
 [-IncludeTotalCount] [-Skip <ulong>] [-First <ulong>] [<CommonParameters>]
```

### Project

```powershell
Get-JiraVersion -Project <AtlassianPS.JiraPS.Project[]> [-Name <string[]>] [-Sort <string>] [-PageSize <int>]
 [-Connection <Object>] [-IncludeTotalCount] [-Skip <ulong>] [-First <ulong>] [<CommonParameters>]
```

## DESCRIPTION

Returns `AtlassianPS.JiraPS.Version` objects.
Use `-Version` to look up a version by ID.
Use `-Project` to retrieve project versions in pages and optionally filter them by name.
Name filtering happens before `-Skip`, `-First`, and `-IncludeTotalCount` are applied across all input projects.

## EXAMPLES

### Example 1

```powershell
Get-JiraVersion -Version 10427
```

Gets the version with ID 10427.

### Example 2

```powershell
Get-JiraVersion -Project 'MAPLE' -Name 'Pilot-*', '*-Preview' -Sort releaseDate
```

Lists versions in MAPLE whose names start with `Pilot-` or end with `-Preview`, sorted by release date.
A version that matches both patterns appears once.

### Example 3

```powershell
Get-JiraVersion -Project 'MAPLE', 'CEDAR' -Name 'Spring-*' -PageSize 20 -Skip 2 -First 4 -IncludeTotalCount
```

Counts matches across both projects, skips the first two matches, and returns up to four of the remaining versions.
Each request asks for up to 20 versions from Jira before name filtering.

## PARAMETERS

### -Connection

Active Jira connection for this operation, or the name of one.
When omitted, the command uses the selected Jira default.
Create connections with Connect-Jira; resolve names with Get-JiraConnection -Name.

```yaml
Type: Object
DefaultValue: None
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -First

The maximum number of matching versions to return across all input projects after skipping.

```yaml
Type: UInt64
DefaultValue: 18446744073709551615
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -IncludeTotalCount

Includes the count of all matching versions across the input projects before applying `-Skip` and `-First`.

```yaml
Type: SwitchParameter
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Name

One or more wildcard patterns to match against project version names.
The default is `*`, which matches all names.
Each version is included once even if several patterns match it.

```yaml
Type: String[]
DefaultValue: '"*"'
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Project
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -PageSize

A positive number of versions to request per page when listing project versions.

```yaml
Type: Int32
DefaultValue: 25
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Project

The key, numeric ID, or project object for the project whose versions to list.
Accepts pipeline input and has the alias `Key`.

```yaml
Type: AtlassianPS.JiraPS.Project[]
DefaultValue: ''
SupportsWildcards: false
Aliases:
- Key
ParameterSets:
- Name: Project
  Position: Named
  IsRequired: true
  ValueFromPipeline: true
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Skip

The number of matching versions to skip across all input projects.

```yaml
Type: UInt64
DefaultValue: 0
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Sort

The order in which Jira lists each project's versions.
Accepted values are `sequence`, `name`, `startDate`, and `releaseDate`.
The default is `name`.

```yaml
Type: String
DefaultValue: '"name"'
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Project
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues:
- sequence
- name
- startDate
- releaseDate
HelpMessage: ''
```

### -Version

The numeric ID or `AtlassianPS.JiraPS.Version` object to look up.
Accepts pipeline input and has the alias `Id`.

```yaml
Type: AtlassianPS.JiraPS.Version[]
DefaultValue: ''
SupportsWildcards: false
Aliases:
- Id
ParameterSets:
- Name: Version
  Position: 0
  IsRequired: true
  ValueFromPipeline: true
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

### AtlassianPS.JiraPS.Version[]

### AtlassianPS.JiraPS.Project[]

## OUTPUTS

### AtlassianPS.JiraPS.Version

## NOTES

This function uses the selected Jira connection unless you pass another connection through `-Connection`.
Use `Connect-Jira` to create a connection.
For anonymous access, create the connection with `Connect-Jira -Anonymous`.

## RELATED LINKS

[about_JiraPS_Authentication](../../about/authentication.html)

[Get-JiraProject](../Get-JiraProject/)

[New-JiraVersion](../New-JiraVersion/)

[Remove-JiraVersion](../Remove-JiraVersion/)

[Set-JiraVersion](../Set-JiraVersion/)

[Move-JiraVersion](../Move-JiraVersion/)

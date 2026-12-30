---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/New-JiraVersion/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/New-JiraVersion/
---

# New-JiraVersion

## SYNOPSIS

Creates a version in a Jira project.

## SYNTAX

### byObject (Default)

```powershell
New-JiraVersion [-InputObject] <AtlassianPS.JiraPS.Version> [-Connection <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### byParameters

```powershell
New-JiraVersion [-Name] <string> [-Project] <AtlassianPS.JiraPS.Project> [-Description <string>] [-Archived <bool>]
 [-Released <bool>] [-ReleaseDate <datetime>] [-StartDate <datetime>] [-Connection <Object>]
 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION

Creates a version from a name and project, or from an `AtlassianPS.JiraPS.Version` object supplied through `-InputObject`.
Returns the new version as an `AtlassianPS.JiraPS.Version` object.
When creating a version from individual parameters, the request sends only the fields you supply, including explicit false values and empty strings.
Dates are sent in `yyyy-MM-dd` format.
When creating from an input object, the command copies its version data, including any optional dates, and Jira assigns a new ID.

## EXAMPLES

### Example 1

```powershell
New-JiraVersion -Name 'Trail Survey' -Project 'MAPLE'
```

Creates a version named Trail Survey in the MAPLE project.

### Example 2

```powershell
New-JiraVersion -Name 'Summer Atlas' -Project 'MAPLE' -StartDate '2027-05-04' -ReleaseDate '2027-06-18' -Released:$false
```

Creates an unreleased version with a planned start date of May 4 and release date of June 18, 2027.

### Example 3

```powershell
$source = Get-JiraVersion -Version 10427
[long]$destinationProjectId = 10612

[AtlassianPS.JiraPS.Version]@{
    Name        = $source.Name
    Project     = $destinationProjectId
    Description = $source.Description
    Archived    = $source.Archived
    Released    = $source.Released
    StartDate   = $source.StartDate
    ReleaseDate = $source.ReleaseDate
} | New-JiraVersion
```

Copies the source version's details into a new version in project 10612 while leaving the source object untouched.

## PARAMETERS

### -Archived

Whether to create the version as archived.
Use `-Archived:$false` to explicitly set it to unarchived.

```yaml
Type: Boolean
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byParameters
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Confirm

Prompts you for confirmation before running the cmdlet.

```yaml
Type: SwitchParameter
DefaultValue: ''
SupportsWildcards: false
Aliases:
- cf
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

### -Description

The description of the new version.
An empty string is sent when supplied explicitly.

```yaml
Type: String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byParameters
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -InputObject

An `AtlassianPS.JiraPS.Version` object whose version data will be copied.
Its `Project` property must contain the destination project's numeric ID as a `long`.
Accepts pipeline input.

```yaml
Type: AtlassianPS.JiraPS.Version
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byObject
  Position: 0
  IsRequired: true
  ValueFromPipeline: true
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Name

The name of the new version.

```yaml
Type: String
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byParameters
  Position: 0
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Project

The project key, numeric ID, or project object for the project where the version will be created.

```yaml
Type: AtlassianPS.JiraPS.Project
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byParameters
  Position: 1
  IsRequired: true
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Released

Whether to create the version as released.
Use `-Released:$false` to explicitly set it to unreleased.

```yaml
Type: Boolean
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byParameters
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -ReleaseDate

The planned release date, sent to Jira in `yyyy-MM-dd` format.

```yaml
Type: DateTime
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byParameters
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -StartDate

The planned start date, sent to Jira in `yyyy-MM-dd` format.

```yaml
Type: DateTime
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: byParameters
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -WhatIf

Shows what would happen if the cmdlet runs.
The cmdlet is not run.

```yaml
Type: SwitchParameter
DefaultValue: ''
SupportsWildcards: false
Aliases:
- wi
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

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

### AtlassianPS.JiraPS.Version

## OUTPUTS

### AtlassianPS.JiraPS.Version

## NOTES

This function uses the selected Jira connection unless you pass another connection through `-Connection`.
Use `Connect-Jira` to create a connection.
For anonymous access, create the connection with `Connect-Jira -Anonymous`.

## RELATED LINKS

[about_JiraPS_Authentication](../../about/authentication.html)

[Get-JiraVersion](../Get-JiraVersion/)

[Remove-JiraVersion](../Remove-JiraVersion/)

[Set-JiraVersion](../Set-JiraVersion/)

[Get-JiraProject](../Get-JiraProject/)

[Move-JiraVersion](../Move-JiraVersion/)

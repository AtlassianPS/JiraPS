---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/Remove-JiraVersion/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/Remove-JiraVersion/
---

# Remove-JiraVersion

## SYNOPSIS

Deletes one or more Jira versions.

## SYNTAX

```powershell
Remove-JiraVersion [-Version] <AtlassianPS.JiraPS.Version[]> [[-Connection] <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION

Looks up each version by ID before deleting it.
The command has a high confirmation impact and prompts by default.
Use `-WhatIf` to preview deletions.
The command produces no output objects.

## EXAMPLES

### Example 1

```powershell
Remove-JiraVersion -Version 10427, 10429 -Confirm
```

Prompts for confirmation before deleting the versions with IDs 10427 and 10429.

### Example 2

```powershell
Get-JiraVersion -Project 'CEDAR' -Name 'Draft-*' | Remove-JiraVersion -WhatIf
```

Previews deleting versions in CEDAR whose names start with `Draft-`.

## PARAMETERS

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
  Position: 1
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Version

One or more numeric version IDs or `AtlassianPS.JiraPS.Version` objects.
Accepts pipeline input.
An ID is required for every target, so a name alone is rejected.

```yaml
Type: AtlassianPS.JiraPS.Version[]
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 0
  IsRequired: true
  ValueFromPipeline: true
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

### AtlassianPS.JiraPS.Version[]

## OUTPUTS

None.

## NOTES

This function uses the selected Jira connection unless you pass another connection through `-Connection`.
Use `Connect-Jira` to create a connection.
For anonymous access, create the connection with `Connect-Jira -Anonymous`.

## RELATED LINKS

[about_JiraPS_Authentication](../../about/authentication.html)

[New-JiraVersion](../New-JiraVersion/)

[Get-JiraVersion](../Get-JiraVersion/)

[Set-JiraVersion](../Set-JiraVersion/)

[Move-JiraVersion](../Move-JiraVersion/)

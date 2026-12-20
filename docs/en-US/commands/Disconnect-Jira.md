---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/Disconnect-Jira/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/Disconnect-Jira/
---
# Disconnect-Jira

## SYNOPSIS

Disconnect Jira locally and invalidate retained handles.

## SYNTAX

### Name (Default)

```powershell
Disconnect-Jira [[-Name] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Connection

```powershell
Disconnect-Jira [-Connection] <Object> [-WhatIf] [-Confirm] [<CommonParameters>]
```

### All

```powershell
Disconnect-Jira -All [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION

Disconnect Jira locally and invalidate retained handles.
Without arguments, Disconnect-Jira disconnects only the current Jira default; an empty pipeline disconnects nothing.
Disconnecting the default leaves the other connections unselected, and the next successful Connect-Jira becomes the default.
Disconnecting clears that connection's cached responses, while selecting an existing connection retains its cache.
A name that matches no connection writes an error.
A disconnected or null connection is rejected.

## EXAMPLES

### EXAMPLE 1

```powershell
$work | Disconnect-Jira
```

Invalidate one retained handle.

### EXAMPLE 2

```powershell
Disconnect-Jira
```

Disconnect only the Jira default.

### EXAMPLE 3

```powershell
Disconnect-Jira -All
```

Disconnect all Jira connections.

### EXAMPLE 4

```powershell
Disconnect-Jira work
```

Disconnect the connection named work.

## PARAMETERS

### -All

Disconnect every Jira connection.
Does nothing when no connection is open.

```yaml
Type: SwitchParameter
DefaultValue: None
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: All
  Position: Named
  IsRequired: true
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

Active Jira connection to disconnect, or the name of one.
When `$PSDefaultParameterValues` sets Connection, Disconnect-Jira without arguments disconnects that connection instead of the Jira default.
In that case, pass any other connection as an argument instead of through the pipeline.

```yaml
Type: Object
DefaultValue: None
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Connection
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

Name of the connection to disconnect, without case sensitivity.
When Name, Connection and All are omitted, the current Jira default is disconnected.

```yaml
Type: String
DefaultValue: None
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Name
  Position: 0
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -WhatIf

Runs the command in a mode that only reports what would happen without performing the actions.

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

### AtlassianPS.Connection

### System.String

## OUTPUTS

None.

## NOTES

Connections belong to one runspace and are never persisted as profiles.

## RELATED LINKS

[Shared authentication](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html)

[Jira authentication](https://atlassianps.org/docs/JiraPS/about/authentication.html)

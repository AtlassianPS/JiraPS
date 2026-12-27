---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/Select-JiraConnection/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/Select-JiraConnection/
---
# Select-JiraConnection

## SYNOPSIS

Select an active connection as the Jira default.

## SYNTAX

### Name (Default)

```powershell
Select-JiraConnection [-Name] <string> [<CommonParameters>]
```

### Connection

```powershell
Select-JiraConnection [-Connection] <Object> [<CommonParameters>]
```

## DESCRIPTION

Select an active connection as the Jira default and return it.
Jira commands that omit Connection use the default.
A name that matches no connection writes an error and keeps the current default.
A disconnected or null connection is rejected.

## EXAMPLES

### EXAMPLE 1

```powershell
Select-JiraConnection work
```

Select the connection named work.

### EXAMPLE 2

```powershell
$admin = Connect-Jira 'https://jira.example.com' -Name admin -Credential (Get-Credential)
$admin | Select-JiraConnection
```

Select a connection object from the pipeline.

## PARAMETERS

### -Connection

Active Jira connection to select, or the name of one.
When `$PSDefaultParameterValues` sets Connection, pass the connection as an argument instead of through the pipeline.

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

Connection name, without case sensitivity.

```yaml
Type: String
DefaultValue: None
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Name
  Position: 0
  IsRequired: true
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

### AtlassianPS.Connection

## NOTES

Connections belong to one runspace and are never persisted as profiles.

## RELATED LINKS

[Shared authentication](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html)

[Jira authentication](https://atlassianps.org/docs/JiraPS/about/authentication.html)

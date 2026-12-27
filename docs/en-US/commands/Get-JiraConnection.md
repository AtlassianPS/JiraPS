---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/Get-JiraConnection/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/Get-JiraConnection/
---
# Get-JiraConnection

## SYNOPSIS

List active Jira connections.

## SYNTAX

### All (Default)

```powershell
Get-JiraConnection [<CommonParameters>]
```

### Name

```powershell
Get-JiraConnection [-Name] <string> [<CommonParameters>]
```

### Default

```powershell
Get-JiraConnection -Default [<CommonParameters>]
```

## DESCRIPTION

List active Jira connections in the order they were opened.
The listing shows each connection's name, whether it is the default, the validated user, the site and the authentication method.
A name that matches no connection writes an error.

## EXAMPLES

### EXAMPLE 1

```powershell
Get-JiraConnection
```

List active Jira connections.

### EXAMPLE 2

```powershell
$work = Get-JiraConnection work
Get-JiraIssue -Key PROJ-1 -Connection $work
```

Find the connection named work and use it for one command.

### EXAMPLE 3

```powershell
Get-JiraConnection -Default
```

Return the current Jira default, or nothing when no connection is selected.

## PARAMETERS

### -Name

Connection name, without case sensitivity.

```yaml
Type: String
Parameter Sets: Name
Aliases: None

Required: True
Position: 0
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Default

Return only the current Jira default connection.

```yaml
Type: SwitchParameter
Parameter Sets: Default
Aliases: None

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters

Supports standard PowerShell common parameters.

## INPUTS

### None

## OUTPUTS

### AtlassianPS.Connection

## NOTES

Connections belong to one runspace and are never persisted as profiles.

## RELATED LINKS

[Shared authentication](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html)

[Jira authentication](https://atlassianps.org/docs/JiraPS/about/authentication.html)

---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/Set-JiraIssue/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/Set-JiraIssue/
---
# Set-JiraIssue

## SYNOPSIS

Modifies an existing issue in Jira.

## SYNTAX

### AssignToUser (Default)

```powershell
Set-JiraIssue -Issue <AtlassianPS.JiraPS.Issue> [-Summary <string>] [-Description <string>] [-FixVersion <AtlassianPS.JiraPS.Version[]>]
 [-Assignee <AtlassianPS.JiraPS.User>] [-Label <string[]>] [-Fields <psobject>] [-AddComment <string>] [-PassThru]
 [-SkipNotification] [-Connection <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Unassign

```powershell
Set-JiraIssue -Issue <AtlassianPS.JiraPS.Issue> [-Summary <string>] [-Description <string>] [-FixVersion <AtlassianPS.JiraPS.Version[]>]
 [-Unassign] [-Label <string[]>] [-Fields <psobject>] [-AddComment <string>] [-PassThru]
 [-SkipNotification] [-Connection <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### UseDefaultAssignee

```powershell
Set-JiraIssue -Issue <AtlassianPS.JiraPS.Issue> [-Summary <string>] [-Description <string>] [-FixVersion <AtlassianPS.JiraPS.Version[]>]
 [-UseDefaultAssignee] [-Label <string[]>] [-Fields <psobject>] [-AddComment <string>] [-PassThru]
 [-SkipNotification] [-Connection <Object>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION

This function modifies an existing issue in Jira.
This can include changing the issue's summary or description, or assigning the issue.

On **Jira Cloud**, both the `-Description` and the `-AddComment` text are interpreted as Markdown and converted to Atlassian Document Format (ADF) before being sent, so familiar Markdown syntax (headings, bold/italic, lists, fenced code blocks, links, Markdown tables) renders as rich text on the issue.
On **Jira Server / Data Center**, both fields are sent verbatim and the legacy wiki-markup syntax continues to apply.
See [`ConvertTo-AtlassianDocumentFormat`](../ConvertTo-AtlassianDocumentFormat/) for the supported Markdown subset.

> Passing `-Description ''` is currently a no-op on both deployments — empty strings are filtered out before the request is built.
> To clear the description field today, set the field via `-Fields @{ description = $null }`.
> The semantics of `-Description ''` (clear vs. ignore) are tracked in the backlog.

## EXAMPLES

### Example 1

```powershell
Set-JiraIssue -Issue TEST-01 -Summary 'Modified issue summary' -Description 'This issue has been modified by PowerShell' -SkipNotification
```

This example changes the summary and description of the Jira issue TEST-01 without updating users by email about the change.

### Example 2

```powershell
$issue = Get-JiraIssue TEST-01
$issue | Set-JiraIssue -Description "$($issue.Description)\`n\`nEdit: Also foo."
```

This example appends text to the end of an existing issue description by using `Get-JiraIssue` to obtain a reference to the current issue and description.

### Example 3

```powershell
Set-JiraIssue -Issue TEST-01 -Unassign
```

This example removes the assignee from Jira issue TEST-01.

### Example 4

```powershell
Set-JiraIssue -Issue TEST-01 -UseDefaultAssignee
```

This example sets the assignee of Jira issue TEST-01 to the project's default assignee.

### Example 5

```powershell
Set-JiraIssue -Issue OPS-42 -Unassign -AddComment 'Returned to the queue for the next shift.'
```

This example records the reason for returning OPS-42 to the queue and clears its assignee.
JiraPS sends the comment and the assignee change in separate requests.

### Example 6

```powershell
$parameters = @{
    labels = @('DEPRECATED')
    AddComment = 'Updated with a script'
    Fields = @{
        customfield_10000 = @(
            @{
                'value' = 'NAME'
            }
        )
    }
}
Set-JiraIssue @parameters -Issue TEST-001, TEST-002
```

This example uses splatting to update "TEST-001" and "TEST-002".

You can read more about splatting in: about_Splatting

## PARAMETERS

### -AddComment

Post a comment on its own or include it in an issue edit.

```yaml
Type: String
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

### -Assignee

New assignee of the issue.

Use `-Unassign` to remove the assignee.
Use `-UseDefaultAssignee` to set the project's default assignee.

Empty strings and `$null` values are not accepted.

```yaml
Type: AtlassianPS.JiraPS.User
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: AssignToUser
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

Replacement description.
An empty string or null clears the description; omission preserves it.

```yaml
Type: String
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

### -Fields

Any additional fields that should be updated.

When you provide field names in `-Fields`, JiraPS first resolves them against edit metadata returned by `Get-JiraIssueEditMetadata` for the target issue.
If a provided key is not present in that scoped metadata, JiraPS falls back to the global `Get-JiraField` catalogue.
Using scoped metadata first avoids ambiguous name matching when duplicate custom-field display names exist across projects.

Inspect [about_JiraPS_CustomFields](../../about/custom-fields.html) for more information.

On **Jira Cloud**, string values supplied for rich-text fields (`description`, `environment`, and custom textarea fields with schema type `doc`) are interpreted as Markdown and converted to Atlassian Document Format (ADF) before being sent, matching the behaviour of the explicit `-Description` parameter.
Plain string fields, numeric fields, dates, etc. are forwarded as-is.
Hashtable / object values are also forwarded as-is — pass a pre-built ADF document if you need full control.
On **Jira Server / Data Center** the value is always forwarded verbatim.

```yaml
Type: PSObject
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

### -FixVersion

Typed versions or version names/IDs to replace on the issue.
An empty array clears fix versions; omission preserves them.

```yaml
Type: AtlassianPS.JiraPS.Version[]
DefaultValue: ''
SupportsWildcards: false
Aliases:
- FixVersions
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

### -Issue

Issue keys, numeric ID strings or typed issue objects.

```yaml
Type: AtlassianPS.JiraPS.Issue
DefaultValue: ''
SupportsWildcards: false
Aliases:
- Key
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: true
  ValueFromPipeline: true
  ValueFromPipelineByPropertyName: true
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -Label

Labels to replace on the issue.
An empty array or null clears labels; omission preserves them.

```yaml
Type: String[]
DefaultValue: ''
SupportsWildcards: false
Aliases:
- Labels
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

### -PassThru

Whether output should be provided after invoking this function.

```yaml
Type: SwitchParameter
DefaultValue: False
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

### -SkipNotification

Whether send notification to users about issue change or not.

```yaml
Type: SwitchParameter
DefaultValue: False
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

### -Summary

New summary of the issue.

```yaml
Type: String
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

### -Unassign

Remove the current assignee of the issue.

```yaml
Type: SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: Unassign
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### -UseDefaultAssignee

Set the issue's assignee to the project's default assignee on Jira Cloud and Data Center.
If the project's default is unassigned, the issue becomes unassigned.

This is useful when you want Jira to automatically determine the assignee based on the project's configuration.

```yaml
Type: SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: UseDefaultAssignee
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

### AtlassianPS.JiraPS.Issue

## OUTPUTS

### AtlassianPS.JiraPS.Issue

If the `-PassThru` parameter is provided, this function will provide a reference to the Jira issue modified.
Otherwise, this function does not provide output.

## NOTES

This function uses the selected Jira connection unless you pass another connection through `-Connection`.
Use `Connect-Jira` to create a connection.
For anonymous access, create the connection with `Connect-Jira -Anonymous`.

## RELATED LINKS

[about_JiraPS_Authentication](../../about/authentication.html)

[about_JiraPS_UpdatingIssues](../../about/updating-issues.html)

[about_JiraPS_CustomFields](../../about/custom-fields.html)

[Get-JiraIssueEditMetadata](../Get-JiraIssueEditMetadata/)

[Get-JiraComponent](../Get-JiraComponent/)

[Get-JiraField](../Get-JiraField/)

[Get-JiraPriority](../Get-JiraPriority/)

[Get-JiraProject](../Get-JiraProject/)

[Get-JiraVersion](../Get-JiraVersion/)

[Set-JiraIssueLabel](../Set-JiraIssueLabel/)

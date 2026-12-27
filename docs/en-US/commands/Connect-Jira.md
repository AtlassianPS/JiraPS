---
external help file: JiraPS-help.xml
Module Name: JiraPS
online version: https://atlassianps.org/docs/JiraPS/commands/Connect-Jira/
locale: en-US
layout: documentation
permalink: /docs/JiraPS/commands/Connect-Jira/
---
# Connect-Jira

## SYNOPSIS

Validate and open a named Jira connection.

## SYNTAX

### Credential (Default)

```powershell
Connect-Jira [-Uri] <uri> [-Name <string>] [-Credential <pscredential>] [-SaveCredential] [-Default] [<CommonParameters>]
```

### ApiToken

```powershell
Connect-Jira [-Uri] <uri> -EmailAddress <string> [-ApiToken <Object>] [-Name <string>] [-SaveCredential] [-Default] [<CommonParameters>]
```

### PersonalAccessToken

```powershell
Connect-Jira [-Uri] <uri> -PersonalAccessToken <Object> [-Name <string>] [-SaveCredential] [-Default] [<CommonParameters>]
```

### Anonymous

```powershell
Connect-Jira [-Uri] <uri> -Anonymous [-Name <string>] [-Default] [<CommonParameters>]
```

## DESCRIPTION

Create and return a named AtlassianPS.Connection after validating the Jira deployment and, for authenticated connections, the current user.
Choose one authentication method: Credential, EmailAddress with ApiToken, PersonalAccessToken, or Anonymous.
Without one, Connect-Jira uses the credential that SaveCredential saved for the same connection name and address, and otherwise prompts for a credential.
Authentication is never borrowed from an existing connection, a saved profile or a credential saved for another address.

The connection is named after the Name parameter, a piped saved profile, or the host of Uri, in that order.
A piped saved profile also supplies the non-secret headers saved with it, which the connection sends with every request to the profile's scheme, host and port.
Piping a profile with headers together with a Uri of another site fails before any request is sent.
Names are unique within Jira without case sensitivity.
Connecting again with the same name, address and user replaces the connection, which stays the default if it was.
A name in use for another address or user is an error; pass another Name or disconnect the existing connection first.

Recognized serverInfo deployment metadata takes precedence; a Jira version is not required.
When metadata is absent or returns HTTP 403, 404 or 405, authenticated connections use the resolved Cloud gateway and the validated current-user response to identify the deployment.
Cloud identities use accountId; Server and Data Center identities use name.
Every authenticated connection validates the current user through myself, including when serverInfo supplies deployment metadata.
Conflicting or ambiguous deployment and identity information fails before registration.
Anonymous connections skip myself.
Without deployment metadata they use Cloud for an explicit Cloud gateway and otherwise assume Server.

Pass the returned object to Jira commands through Connection.
The first successful connection becomes the Jira default, so subsequent commands can omit Connection.
Later connections preserve the existing default unless Default is supplied.

## EXAMPLES

### EXAMPLE 1

```powershell
Connect-Jira 'https://work.atlassian.net' -EmailAddress 'me@example.com' -ApiToken $env:JIRA_API_TOKEN
Get-JiraIssue -Key PROJ-1
```

Connect to Jira Cloud and retrieve an issue through the default connection.
The connection is named `work.atlassian.net`.
Use the normal Cloud site URL; discovery identifies the site and resolves the API gateway.

### EXAMPLE 2

```powershell
$token = Read-Host 'Jira PAT' -AsSecureString
$internal = Connect-Jira 'https://jira.example.com/jira' -Name internal -PersonalAccessToken $token
Get-JiraProject -Connection $internal
```

Connect to Data Center using a masked PAT input and list accessible projects through the returned connection.

### EXAMPLE 3

```powershell
Add-AtlassianServerConfiguration -Name work -Type Jira -Uri 'https://work.atlassian.net'
Get-AtlassianServerConfiguration -Name work | Connect-Jira -EmailAddress 'me@example.com' -ApiToken (Get-Secret JiraToken)
```

Save a non-secret endpoint profile, then connect to it with a token from a secret vault.
The connection is named after the profile.
A profile of another product fails before any request is sent.
Get-Secret requires Microsoft.PowerShell.SecretManagement and a configured vault; the vault module is optional.

### EXAMPLE 4

```powershell
Connect-Jira 'https://jira.example.com/jira' -Name admin -Credential (Get-Credential) -Default
```

Connect to Data Center with a username and password, and make the new connection the default.

### EXAMPLE 5

```powershell
$public = Connect-Jira 'https://jira.example.com' -Name public -Anonymous
Get-JiraProject -Connection $public
```

Create an anonymous connection and list publicly accessible projects.
The Jira endpoint and requested operation must permit anonymous access.

### EXAMPLE 6

```powershell
Add-AtlassianServerConfiguration -Name internal -Type Jira -Uri 'https://jira.example.com' -Headers @{ 'X-Route' = 'blue' }
Get-AtlassianServerConfiguration -Name internal | Connect-Jira -PersonalAccessToken $token
Invoke-JiraMethod '/rest/api/2/myself' -Connection internal -Headers @{ 'X-Route' = 'green' }
```

Save a routing header once and reuse it for every request to the configured site.
The last command overrides the saved header for that one request.

### EXAMPLE 7

```powershell
Connect-Jira 'https://work.atlassian.net' -EmailAddress 'me@example.com' -ApiToken $token -SaveCredential
Disconnect-Jira work.atlassian.net
Connect-Jira 'https://work.atlassian.net'
```

Save the credential once, then connect without a token.
The last command also works in every later PowerShell session.

## PARAMETERS

### -Uri

Jira endpoint for the new connection: an absolute HTTP or HTTPS URI without user information, query or fragment.
For Jira Cloud, supply the address at which you open Jira: `https://<site>.atlassian.net` or a custom domain.
For ApiToken, site discovery resolves the API gateway automatically.
A gateway URL such as `https://api.atlassian.com/ex/jira/<cloudId>` is accepted; without Name the connection is then named `api.atlassian.com`.
For Data Center, include any Jira context path, such as /jira.
Binds from the Uri property of a piped saved profile.

```yaml
Type: Uri
Parameter Sets: (All)
Aliases: None

Required: True
Position: 0
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -Name

Connection name, unique without case sensitivity within Jira.
Binds from the Name property of a piped saved profile.

```yaml
Type: String
Parameter Sets: (All)
Aliases: None

Required: False
Position: Named
Default value: The profile name, otherwise the host of Uri
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -Credential

Credential for the new connection: Data Center username and password, or a Jira Cloud email and API token.
Both the username and password must be nonempty.
Credential sends the request directly to the selected site.
If an atlassian.net site rejects it with HTTP 401, JiraPS warns that scoped tokens require EmailAddress with ApiToken and reports the original error.
Use EmailAddress with ApiToken for automatic Cloud site discovery and gateway routing.

```yaml
Type: PSCredential
Parameter Sets: Credential
Aliases: None

Required: False
Position: Named
Default value: The saved credential, otherwise a prompt
Accept pipeline input: False
Accept wildcard characters: False
```

### -EmailAddress

Jira Cloud authentication email for ApiToken.

```yaml
Type: String
Parameter Sets: ApiToken
Aliases: None

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ApiToken

Cloud API token as a nonempty string or SecureString.
The module keeps its own copy of the secret and resolves a normal Cloud site URL automatically.
Supply it with EmailAddress: Connect-Jira does not prompt for a missing token, because the prompt would show the secret.

```yaml
Type: Object
Parameter Sets: ApiToken
Aliases: None

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -PersonalAccessToken

Data Center personal access token as a nonempty string or SecureString.
PAT is an alias.
No username is required.

```yaml
Type: Object
Parameter Sets: PersonalAccessToken
Aliases: PAT

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Anonymous

Connect without authentication when the Jira endpoint permits it.
When serverInfo omits the deployment type or returns HTTP 403, 404 or 405, a successful connection does not confirm anonymous access.
Never borrows the default connection identity.

```yaml
Type: SwitchParameter
Parameter Sets: Anonymous
Aliases: None

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -SaveCredential

Save the credential for later sessions, after Jira accepts it.
Connecting again with the same name and address then needs no authentication parameter.
A credential saved before for the same name and address is replaced; a name saved for another address is an error, and the connection stays open.
The credential is encrypted on Windows only; on Linux and macOS, only your user account can open the file.
Use Get-AtlassianSavedCredential and Remove-AtlassianSavedCredential to list and remove saved credentials.

```yaml
Type: SwitchParameter
Parameter Sets: Credential, ApiToken, PersonalAccessToken
Aliases: None

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Default

Select the successfully validated new connection as the Jira default.
The first successful connection becomes the default automatically.
Later connections preserve an existing default unless this switch is supplied.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases: None

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters

Supports standard PowerShell common parameters.

## INPUTS

### AtlassianPS.ServerData

A saved profile from Get-AtlassianServerConfiguration binds Uri and Name, and supplies its saved headers.

## OUTPUTS

### AtlassianPS.Connection

## NOTES

Connections belong to one runspace and are never persisted as profiles.

## RELATED LINKS

[Shared authentication](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html)

[Jira authentication](https://atlassianps.org/docs/JiraPS/about/authentication.html)

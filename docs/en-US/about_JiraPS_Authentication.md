---
locale: en-US
layout: documentation
title: Authentication
online version: https://atlassianps.org/docs/JiraPS/about/authentication.html
Module Name: JiraPS
permalink: /docs/JiraPS/about/authentication.html
---
# Authentication

## about_JiraPS_Authentication

# SHORT DESCRIPTION

Connect to Jira, choose an identity and migrate v2 session scripts.

# LONG DESCRIPTION

JiraPS keeps named live connections in AtlassianPS.Configuration, which also stores non-secret endpoint profiles.
The shared [authentication guide](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html) describes token handling and profiles.
This Jira candidate is experimental.

## Quick start

```powershell
Connect-Jira 'https://work.atlassian.net' -EmailAddress 'me@example.com' -ApiToken $env:JIRA_API_TOKEN
Get-JiraIssue -Key PROJ-1
$admin = Connect-Jira 'https://work.atlassian.net' -Name admin -EmailAddress 'admin@example.com' -ApiToken (Read-Host 'Admin Jira token' -AsSecureString)
Get-JiraIssue -Key PROJ-1 -Connection $admin
Get-JiraConnection
Select-JiraConnection admin
Disconnect-Jira admin
```

The first connection is named after its host, `work.atlassian.net`, and becomes the Jira default.
Opening admin leaves the first connection selected unless Default is requested.
An explicit per-call connection does not change the default.
Disconnecting the default leaves the other connections unselected; the next connection you open becomes the default.

Ordinary Jira commands accept an optional Connection: a connection object or the name of an active connection.
Use Connect-Jira to set the endpoint and authentication.
Tab completion offers the names of the active connections; an unknown name is an error before any request.
Passing a connection that is null, such as the result of a lookup that found nothing, is an error rather than a silent fallback to the default.
The same checks apply to connection names set through `$PSDefaultParameterValues`.

## Using a connection in a pipeline

Pass the connection to each command that uses it.

```powershell
Get-JiraIssue -Key PROJ-1 -Connection admin | Set-JiraIssue -Summary 'Updated summary' -Connection admin -WhatIf
```

JiraPS rejects objects that identify a different site.
A key or ID alone carries no site information, so JiraPS looks it up on the selected site.
Keep the original object in the pipeline to preserve the site check.

## Deployment support

| Deployment | Inputs | Request authentication |
| --- | --- | --- |
| Jira Cloud | EmailAddress plus ApiToken, either string or SecureString | Basic email/token, with automatic site discovery and API endpoint resolution |
| Jira Cloud compatibility | PSCredential containing email and API token | Basic at the selected endpoint; use explicit ApiToken inputs for automatic scoped-token routing |
| Jira Data Center | PersonalAccessToken, either string or SecureString | Bearer without a username |
| Jira Data Center | PSCredential containing username/password | Basic |
| Permitted anonymous endpoints | Anonymous | Fresh anonymous context |

Use HTTPS for production endpoints.
Explicit HTTP endpoints remain available for local Data Center test environments.
No browser OAuth, SSO, automatic refresh or cookie-login requirement is added.

## Deployment discovery on restricted installations

Connect-Jira prefers a recognized deploymentType from serverInfo without requiring a version.
If metadata is absent or restricted with HTTP 403, 404 or 405, a successful myself response identifies Cloud through accountId or Server/Data Center through name.
A resolved Cloud gateway also provides Cloud evidence.
When connecting directly to a gateway, site resource links come from the baseUrl of serverInfo or, for an authenticated connection, from the self link of myself; relative resources remain available when neither is present.
Conflicting evidence or a response containing both identity formats fails.
Authentication, network, TLS and server failures remain errors.

Deployment detection is automatic; Server and Data Center use the same API family.
Every authenticated connection validates the current user through myself, including when serverInfo supplies deployment metadata.

Anonymous connections require recognized deployment metadata from /rest/api/2/serverInfo.
If that endpoint is restricted or does not identify the deployment, allow anonymous access to it or use an authenticated connection.

## Authentication examples

Choose the authentication method supported by your Jira deployment.
Each example creates a connection and uses it for a Jira operation.

### Jira Cloud API token

```powershell
$token = Read-Host 'Jira API token' -AsSecureString
$cloud = Connect-Jira -Name cloud -Uri 'https://work.atlassian.net' -EmailAddress 'me@example.com' -ApiToken $token
Get-JiraIssue -Key PROJ-1 -Connection $cloud
```

Supply the normal Cloud site URL and your authentication email.
Connect-Jira discovers the API gateway and validates the supplied identity before returning the connection.

### Data Center personal access token

```powershell
$token = Read-Host 'Jira PAT' -AsSecureString
$internal = Connect-Jira -Name internal -Uri 'https://jira.example.com/jira' -PersonalAccessToken $token
Get-JiraProject -Connection $internal
```

Use the Data Center endpoint, including its context path when Jira is hosted below /jira.
A PAT authenticates without a username.

### Username and password

```powershell
$credential = Get-Credential
$basic = Connect-Jira -Name basic -Uri 'https://jira.example.com/jira' -Credential $credential
Get-JiraIssue -Key PROJ-1 -Connection $basic
```

Supply a Data Center username and password through the credential prompt.
For Jira Cloud credential compatibility, the credential contains an email and API token; use EmailAddress with ApiToken for automatic site discovery and scoped-token routing.

### Anonymous access

```powershell
$public = Connect-Jira -Name public -Uri 'https://jira.example.com' -Anonymous
Get-JiraProject -Connection $public
```

The endpoint and requested operation must permit anonymous access.
Anonymous is explicit and never borrows an existing connection's identity.
Ordinary Jira commands use their selected connection.
Create an anonymous connection explicitly when the endpoint permits it.

### Saved endpoint profiles

```powershell
Add-AtlassianServerConfiguration -Name work -Type Jira -Uri 'https://work.atlassian.net'
$token = Read-Host 'Jira API token' -AsSecureString
Get-AtlassianServerConfiguration -Name work | Connect-Jira -EmailAddress 'me@example.com' -ApiToken $token
Get-JiraIssue -Key PROJ-1 -Connection work
```

The saved profile can be reused in another PowerShell session.
It stores endpoint settings; supply authentication each time you create a live connection.
A piped profile names the connection unless Name is supplied.
A profile of another product fails before any request is sent.

### Routing headers

```powershell
Add-AtlassianServerConfiguration -Name internal -Type Jira -Uri 'https://jira.example.com' -Headers @{ 'X-Route' = 'blue' }
Get-AtlassianServerConfiguration -Name internal | Connect-Jira -PersonalAccessToken $token
```

Headers saved with a profile are sent with every request of the connection created from it, such as the routing headers a proxy or load balancer expects.
Save only non-secret values because profiles store headers in plain text.
Configuration rejects common credential headers such as `Authorization`, `Proxy-Authorization` and `Cookie`.
The headers go only to the scheme, host and port of the profile's URI.
When using `-ApiToken`, only site discovery carries them.
JiraPS omits them from requests to the Jira Cloud API gateway.
`Invoke-JiraMethod -Headers` overrides a saved header for that one request.
A connection created without a piped profile has no saved headers.
Piping a profile with headers together with a Uri of another site fails before any request is sent.
With `-Verbose` or `-Debug`, each request lists the names of the headers it sends; only `Accept` and `Content-Type` show their values.

## Cloud site and API endpoints

Supply your normal HTTPS commercial Atlassian site URL.
For ApiToken authentication, JiraPS reads /_edge/tenant_info without authentication, validates cloudId and builds the fixed api.atlassian.com Jira gateway route.
Discovery does not prove the supplied identity; Connect also validates Jira metadata and the authenticated myself endpoint.
Failed discovery does not select Data Center or change an existing default.

| Context value | Meaning |
| --- | --- |
| SiteUri | The user's browser site URL |
| CloudId | Non-secret identifier returned by site discovery |
| BaseUri | Frozen API route, such as https://api.atlassian.com/ex/jira/cloudId |

The gateway prefix survives leading-slash resources, nested lookups, retries and pagination.
Matching site REST URLs returned by Jira are translated to the selected gateway.
Another cloudId, another product path, unexpected origin or encoded path escape is rejected before authentication is attached.

Explicit gateway endpoints are an advanced alternative when site discovery is unavailable.
Without Name, a connection to an explicit gateway endpoint is named `api.atlassian.com`; pass Name to open more than one.
Custom domains and other Atlassian environments require separately validated support; JiraPS does not guess their gateway.

Atlassian's [API-token guide](https://support.atlassian.com/atlassian-account/docs/manage-api-tokens-for-your-atlassian-account/) documents gateway routing for scoped tokens.
No token kind is inferred from its length or prefix, and domain operations do not retry against another authentication endpoint.

## Permissions and scopes

Creation-time identity validation needs permission to access Jira and the scopes documented for [Get current user](https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-myself/#api-rest-api-3-myself-get).
Its classic scope is read:jira-user; granular alternatives include read:application-role:jira, read:group:jira, read:user:jira and read:avatar:jira.
Issue retrieval needs the scopes of [Get issue](https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issues/#api-rest-api-3-issue-issueidorkey-get), in addition to project and issue permissions.
A successful Connect does not establish access to every operation.
For a read-only scoped API token that validates identity and reads issues, the complete classic scope list is `read:jira-user` and `read:jira-work`.
A 401 with "scope does not match" or a 403 can indicate missing scopes; check the requested operation before replacing otherwise valid credentials.

## Connection selection

```powershell
Get-JiraIssue -Issue PROJ-1 -Connection work
Select-JiraConnection work
Get-JiraIssue -Issue PROJ-2
```

Connection chooses an active Jira connection, by object or by name, for an operation.
Omitting Connection uses the selected Jira default.
Nested lookups, retries and subsequent pages reuse that same resolved context.
Authentication is supplied when creating the connection; per-call Credential and the Session alias are removed.
For a different identity or endpoint, create another connection with Connect-Jira and pass it to the command.
New-JiraUser and Set-JiraUser use EmailAddress only for the user field.
Invoke-JiraMethod selects its connection the same way; authentication belongs on Connect-Jira.

## Migration from JiraPS v2

| Removed interface | Replacement |
| --- | --- |
| New-JiraSession | Connect-Jira with an explicit endpoint or saved profile |
| Get-JiraSession | Get-JiraConnection; use Default for the selected Jira connection |
| Set-JiraSession | Select-JiraConnection |
| Remove-JiraSession | Disconnect-Jira |
| Session parameter | Connection |
| Get-JiraConfigServer | Get-JiraConnection endpoint properties or an explicit shared profile |
| Set-JiraConfigServer | Add/Set-AtlassianServerConfiguration for a named endpoint profile |
| Credential-only request or per-call credential override | Create a connection with authentication and pass Connection |
| AtlassianPS.JiraPS.Session | AtlassianPS.Connection |
| Invoke-JiraMethod StoreSession | Connect-Jira |

No command imports the installed module's legacy server_config automatically.
Saved profiles and live connections remain independent.
JiraAgilePS's existing package still pins JiraPS 2.16.0 and has not adopted this v3 contract.
Use separate processes for existing Agile/v2 workflows and the v3 candidate.

# SEE ALSO

[about_AtlassianPS_Authentication](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html)

[Connect-Jira](https://atlassianps.org/docs/JiraPS/commands/Connect-Jira/)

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

Connect to Jira Cloud or Data Center, choose which connection a command uses, and migrate v2 session scripts.

# LONG DESCRIPTION

JiraPS signs in through `Connect-Jira`, which returns a named connection for the current PowerShell session.
Commands use the default connection, or the one you pass with `-Connection`.
AtlassianPS.Configuration holds the live connections and the saved endpoint profiles that survive a restart.

This guide covers what is specific to Jira.
The shared [authentication guide](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html) of AtlassianPS.Configuration explains how to pass secrets safely, save profiles, use several connections and send routing headers.

This Jira candidate is experimental.

## Quick start

```powershell
$token = Read-Host 'Jira API token' -AsSecureString
Connect-Jira 'https://work.atlassian.net' -EmailAddress 'me@example.com' -ApiToken $token
Get-JiraIssue -Key PROJ-1
Disconnect-Jira work.atlassian.net
```

The first connection is named after its host, `work.atlassian.net`, and becomes the Jira default.
Later commands use the default until you select another one or disconnect it.

## Choose how to sign in

| Deployment | Supply | Sent as |
| --- | --- | --- |
| Jira Cloud | `-EmailAddress` and `-ApiToken` | Basic authentication through the Atlassian API gateway, found by site discovery |
| Jira Cloud, compatibility | `-Credential` with your email address and API token | Basic authentication directly to the site; scoped API tokens do not work this way |
| Jira Data Center | `-PersonalAccessToken`, alias `-PAT` | Bearer token, without a username |
| Jira Data Center | `-Credential` with a username and password | Basic authentication |
| Endpoint that allows anonymous access | `-Anonymous` | No authentication |

Token parameters accept a nonempty string or a SecureString.
Without any authentication parameter, `Connect-Jira` uses the [saved credential](#save-your-credential) of the connection or prompts for one.
`Connect-Jira` never prompts for a missing API token, because the prompt would show the secret.

Use HTTPS for production endpoints, because Basic authentication encodes credentials without encrypting them.
Explicit HTTP endpoints remain available for local Data Center test environments.
JiraPS does not implement browser OAuth, SSO, cookie login or automatic token refresh.

### Jira Cloud with an API token

```powershell
$token = Read-Host 'Jira API token' -AsSecureString
$cloud = Connect-Jira 'https://work.atlassian.net' -Name cloud -EmailAddress 'me@example.com' -ApiToken $token
Get-JiraIssue -Key PROJ-1 -Connection $cloud
```

Use the address at which you open Jira, either `https://<site>.atlassian.net` or your company's custom domain, and the email address of your Atlassian account.
Classic and scoped API tokens both work; [Jira Cloud site discovery](#jira-cloud-site-discovery) explains how.
Create tokens in your [Atlassian account](https://support.atlassian.com/atlassian-account/docs/manage-api-tokens-for-your-atlassian-account/).

### Jira Data Center with a personal access token

```powershell
$token = Read-Host 'Jira PAT' -AsSecureString
$internal = Connect-Jira 'https://jira.example.com/jira' -Name internal -PersonalAccessToken $token
Get-JiraProject -Connection $internal
```

Include the context path when Jira is hosted below one, such as `/jira`.
A personal access token authenticates without a username.

### Username and password

```powershell
$basic = Connect-Jira 'https://jira.example.com/jira' -Name basic -Credential (Get-Credential)
Get-JiraIssue -Key PROJ-1 -Connection $basic
```

Enter a Data Center username and password at the prompt.
For Jira Cloud, a credential with your email address and API token connects directly to the site.
If Jira rejects it, `Connect-Jira` warns that scoped tokens need `-EmailAddress` with `-ApiToken`.

### Anonymous access

```powershell
$public = Connect-Jira 'https://jira.example.com' -Name public -Anonymous
Get-JiraProject -Connection $public
```

The endpoint and each requested operation must permit anonymous access.
An anonymous connection never borrows the identity of another connection.
When Jira omits the deployment type, check the [deployment JiraPS selects](#deployment-detection) with `Connect-Jira -Verbose`.

## Scenarios

### Reuse a site after restarting PowerShell

Save the endpoint once.

```powershell
Add-AtlassianServerConfiguration -Name work -Type Jira -Uri 'https://work.atlassian.net'
```

In each new session, supply the token again and connect with the profile, or [save the credential](#save-your-credential).

```powershell
$token = Read-Host 'Jira API token' -AsSecureString
Get-AtlassianServerConfiguration -Name work | Connect-Jira -EmailAddress 'me@example.com' -ApiToken $token
Get-JiraIssue -Key PROJ-1 -Connection work
```

A profile stores endpoint settings, never authentication.
A piped profile names the connection unless you pass `-Name`.
A profile of another product fails before any request is sent.

### Save your credential

```powershell
$token = Read-Host 'Jira API token' -AsSecureString
Connect-Jira 'https://work.atlassian.net' -EmailAddress 'me@example.com' -ApiToken $token -SaveCredential

# In every later session
Connect-Jira 'https://work.atlassian.net'
```

A saved credential belongs to the connection name and the full address.
If you connected with a profile or `-Name`, use the same one again.
To replace a rotated token, connect with the new one and `-SaveCredential`.
`Disconnect-Jira` leaves the saved credential in place; remove it with `Remove-AtlassianSavedCredential -Name work.atlassian.net -Product Jira`.

The secret is encrypted on Windows only.
The [shared guide](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html#save-your-credential) explains where it is saved and how it is protected.

### Run a script in a CI pipeline

```powershell
$jira = Connect-Jira 'https://work.atlassian.net' -Name ci -EmailAddress $env:JIRA_EMAIL -ApiToken $env:JIRA_API_TOKEN
Get-JiraIssue -Query 'project = PROJ AND status = "Ready for release"' -Connection $jira |
    Invoke-JiraIssueTransition -Transition 'Released' -Connection $jira -WhatIf
```

Replace the status and transition with names from your workflow and review the preview before removing `-WhatIf`.
Read the token from a secret variable of the pipeline so it never appears in the script.
Pass the connection to every command, so a later change of the default cannot redirect the script.
The connection ends with the PowerShell process; jobs, runspaces and new processes must connect again.

### Work on two sites

```powershell
$workToken = Read-Host 'Work API token' -AsSecureString
$labToken = Read-Host 'Lab personal access token' -AsSecureString
Connect-Jira 'https://work.atlassian.net' -EmailAddress 'me@example.com' -ApiToken $workToken -Default
Connect-Jira 'https://jira.lab.example.com' -Name lab -PersonalAccessToken $labToken

Get-JiraIssue -Key PROJ-1                  # work.atlassian.net, the default
Get-JiraIssue -Key LAB-7 -Connection lab   # lab, for this command only
Select-JiraConnection lab                  # lab becomes the default
Get-JiraConnection                         # lists both connections
```

Opening `lab` leaves the first connection the default unless you pass `-Default` to `Connect-Jira`.
`-Connection` takes a connection object or the name of an active connection, and tab completion offers the names.
Names are unique within Jira and are not case sensitive.
Connecting again with the same name, address and user replaces the connection, for example after you rotate a token.
The new connection stays the default if the old one was, and variables that hold the old connection stop working.
A name in use for another address or user is an error.
An explicit `-Connection` never changes the default.

`Disconnect-Jira lab` removes the connection and its cached responses.
Disconnecting the default leaves no default; the next connection you open, or the one you select, becomes the default.

### Read as yourself and change as an administrator

```powershell
$site = 'https://work.atlassian.net'
$reader = Connect-Jira $site -Name reader -EmailAddress 'me@example.com' -ApiToken (Read-Host 'My Jira token' -AsSecureString)
$admin = Connect-Jira $site -Name admin -EmailAddress 'admin@example.com' -ApiToken (Read-Host 'Admin Jira token' -AsSecureString)
Get-JiraIssue -Key PROJ-1 -Connection $reader |
    Set-JiraIssue -Summary 'Updated summary' -Connection $admin -WhatIf
```

Each command uses its own connection, so one pipeline can read with your account and write with another.
Objects carry the site they were read from, and a command rejects objects from a different site before sending a request.
A copy of a Data Center site is an exception if it [still names the original](#jira-data-center-behind-another-address).
Two accounts on the same site can share objects.
A key or ID alone carries no site, so JiraPS looks it up on the selected connection.
To act on an item of another site, pass its key or ID on purpose rather than the object.

### Set the connection once for several commands

Commands resolve connection names set through `$PSDefaultParameterValues` with the same checks as an explicit `-Connection`.

```powershell
& {
    $PSDefaultParameterValues = @{} + $PSDefaultParameterValues
    $PSDefaultParameterValues['*-Jira*:Connection'] = 'admin'
    Get-JiraIssue -Key PROJ-1 | Set-JiraIssue -Summary 'Updated summary' -WhatIf
}
```

The script block works on a local copy, so your previous defaults survive even if a command fails.
The optional [Spread module](https://www.powershellgallery.com/packages/Spread/1.1.1.0) offers a shorter form that applies to every command with a `-Connection` parameter in the block.

```powershell
Invoke-WithParameter -ScriptBlock {
    Get-JiraIssue -Key PROJ-1 | Set-JiraIssue -Summary 'Updated summary' -WhatIf
} -Connection admin
```

## Choosing a connection

Commands that send requests accept a connection object or the name of an active connection through `-Connection`.
Omitting it uses the selected Jira default.
An unknown name is an error before any request.
Passing `$null`, such as the result of a lookup that found nothing, is an error rather than a silent fallback to the default.
A connection name in `$PSDefaultParameterValues` that no longer exists stops the command in the same way.

One command uses one resolved connection for nested lookups, retries and pagination.
Authentication belongs to `Connect-Jira`; commands have no per-call `-Credential`.
For a different identity or endpoint, create another connection and pass it to the command.
`Invoke-JiraMethod` selects its connection the same way.
`New-JiraUser` and `Set-JiraUser` use `-EmailAddress` only for the user's email field.

Confirmation prompts and `-WhatIf` name the selected connection and the affected resource.

## Routing headers

```powershell
Add-AtlassianServerConfiguration -Name internal -Type Jira -Uri 'https://jira.example.com' -Headers @{ 'X-Route' = 'blue' }
$token = Read-Host 'Jira PAT' -AsSecureString
Get-AtlassianServerConfiguration -Name internal | Connect-Jira -PersonalAccessToken $token
Invoke-JiraMethod '/rest/api/2/myself' -Connection internal -Headers @{ 'X-Route' = 'green' }
```

Save headers that a proxy or load balancer expects with the profile.
The connection created from the profile sends them with every request to the profile's scheme, host and port.
A connection created without a piped profile has no saved headers.
Piping a profile with headers together with a `-Uri` of another site fails before any request is sent.

With `-ApiToken`, only site discovery carries the saved headers.
Requests to the Atlassian API gateway and other hosts never carry them.
`Invoke-JiraMethod -Headers` overrides a saved header for one request, as the last line shows.

Profiles store headers in plain text, so save only non-secret values.
Configuration rejects common credential headers such as `Authorization`, `Proxy-Authorization` and `Cookie`.

## Jira Cloud site discovery

![Connect-Jira reads the cloudId from the site without credentials, builds the api.atlassian.com gateway route, and validates serverInfo and myself there with the email address and API token](diagrams/cloud-connect.svg)

Supply the HTTPS URL of your commercial Atlassian Cloud site, or its custom domain.
With `-ApiToken`, JiraPS reads `/_edge/tenant_info` from the site without authentication, validates the cloudId, and builds the fixed `api.atlassian.com` gateway route for Jira.
Atlassian's [API token guide](https://support.atlassian.com/atlassian-account/docs/manage-api-tokens-for-your-atlassian-account/) documents this gateway for scoped tokens; JiraPS uses it for classic tokens too.
Discovery does not prove your identity; `Connect-Jira` then validates Jira metadata and `myself` through the gateway.
Failed discovery does not fall back to Data Center or change the existing default.

Atlassian [does not accept API tokens on custom domains](https://jira.atlassian.com/browse/AX-649), so JiraPS never sends requests for issues or other data there.
With `-ApiToken`, the custom domain receives only the request for the cloudId, without credentials.
With `-Credential`, it also receives the first request, which returns the `atlassian.net` address of the site; all later requests go to that address.
With `-ApiToken`, you can also supply an address that redirects to the site in one step.
If that fails, or with `-Credential` or a saved server that has headers, supply the address your browser shows after you open Jira.

| Connection property | Meaning |
| --- | --- |
| Uri | The address you connected to, which listings show |
| CloudId | Non-secret identifier returned by site discovery |

The gateway route survives leading-slash resources, nested lookups, retries and pagination.
JiraPS accepts REST links and objects from the site that answered discovery and the site address Jira reports.
It sends requests for both through the same gateway.
An address that only redirects to the site can belong to another Jira installation, so JiraPS rejects links and objects from that address.
Another cloudId, another product path, an unexpected origin or an encoded path escape is rejected before authentication is attached.
JiraPS infers no token kind from its length or prefix, and never retries a request against another authentication endpoint.

You can connect to an explicit gateway URL when site discovery is unavailable.
Without `-Name`, such a connection is named `api.atlassian.com`; pass `-Name` to open more than one.
JiraPS learns the site from `baseUrl` in `serverInfo` or, for an authenticated connection, from the `self` link of `myself`; relative resources still work when neither is present.
If the gateway reports a custom site address, JiraPS can recognize REST links for that site.
Requests still go to the gateway.

## Jira Data Center behind another address

You can connect to Jira Data Center through a port forward, a proxy or a second DNS name, even if its links name another address.
`Connect-Jira` reads that address from the `self` link of `myself` or, without one, from `baseUrl` in `serverInfo`.
Commands accept objects and links with that address and send every request to the `-Uri` you connected to.
Both addresses can be on the same host with different context paths; JiraPS then matches a link to the longer path that fits.

A copy of a production Jira, such as a staging system, often still reports the address of production.
JiraPS cannot tell most of its objects apart from those of production, so a command could change an item on the wrong system.
`Connect-Jira` warns when two connections with different addresses name the same site.
Pass `-Connection` to every command when you work with both.
To avoid this, make the copy use its own address in its links: check its base URL, and the proxy name in its Tomcat connector or reverse proxy.

## Permissions and scopes

`Connect-Jira` validates your identity with [Get current user](https://developer.atlassian.com/cloud/jira/platform/rest/v2/api-group-myself/#api-rest-api-2-myself-get).
A scoped token needs its classic scope `read:jira-user`, or the granular scopes `read:application-role:jira`, `read:group:jira`, `read:user:jira` and `read:avatar:jira`.
Each command needs the scopes of its operation as well, such as those of [Get issue](https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issues/#api-rest-api-3-issue-issueidorkey-get), plus the project and issue permissions of the account.
For a read-only token that connects and reads issues, the complete classic scope list is `read:jira-user` and `read:jira-work`.
A successful connection does not grant access to every operation.

A 401 with "scope does not match", or a 403, can mean the token lacks a scope.
Check the scopes of the failing operation before you replace otherwise valid credentials.

## Deployment detection

Detection is automatic; Server and Data Center use the same API family.
`Connect-Jira` prefers a recognized `deploymentType` from `serverInfo` and does not need a Jira version.
Every authenticated connection also validates the current user through `myself`.

When `serverInfo` is absent or returns HTTP 403, 404 or 405, an authenticated connection identifies the deployment from `myself`: `accountId` means Cloud, `name` means Server or Data Center.
A resolved Cloud gateway is also Cloud evidence.
Conflicting evidence, or a response with both identity formats, fails before the connection is registered.
Authentication, network, TLS and server failures remain errors.

Anonymous connections skip `myself`.
If `serverInfo` omits the deployment type or returns HTTP 403, 404 or 405, JiraPS treats an explicit Cloud gateway as Cloud and otherwise assumes Server.
In that case, connecting does not confirm anonymous access to the site.

## Troubleshooting

Run `Connect-Jira` or the failing command with one or both of these switches:

- `-Verbose` shows what the command does: the method, address, status and duration of each request, including failures, discovery and retries, and choices such as the deployment type.
- `-Debug` shows the details: the parameters of each command, and the query and header names of each request.
  Only the headers `Accept` and `Content-Type` show their values.
  Query parameters whose names indicate credentials, such as `os_password`, `Authorization` or `api_key`, show `[REDACTED]`.

`-Debug` does not include the `-Verbose` messages.
Both hide authentication values.
Check debug output before you share it, because queries can contain names, account IDs and search text, and a secret in a parameter with an ordinary name is not recognized.

## Migration from JiraPS v2

| Removed interface | Replacement |
| --- | --- |
| `New-JiraSession` | `Connect-Jira` with an endpoint or a piped saved profile |
| `Get-JiraSession` | `Get-JiraConnection`; `-Default` returns the selected connection |
| `Set-JiraSession` | `Select-JiraConnection` |
| `Remove-JiraSession` | `Disconnect-Jira` |
| `-Session` parameter | `-Connection` |
| `Get-JiraConfigServer` | The endpoint properties of `Get-JiraConnection`, or `Get-AtlassianServerConfiguration` |
| `Set-JiraConfigServer` | `Add-AtlassianServerConfiguration` or `Set-AtlassianServerConfiguration` for a named profile |
| Per-call `-Credential` | Create a connection with authentication and pass `-Connection` |
| `Invoke-JiraMethod -StoreSession` | `Connect-Jira` |
| `JiraPS.Session` type | `AtlassianPS.Connection` |

No command imports the legacy `server_config` file automatically; save the endpoint again as a profile.
Saved profiles and live connections remain independent.
The [v3 migration guide](https://atlassianps.org/docs/JiraPS/about/migration-v3.html) has before and after examples for the other changes.

The published JiraAgilePS still requires JiraPS 2.16.0 and does not use v3 connections.
Run existing JiraAgilePS or v2 scripts in a separate PowerShell process from v3 scripts.

# SEE ALSO

[about_AtlassianPS_Authentication](https://atlassianps.org/docs/AtlassianPS.Configuration/about/authentication.html)

[about_JiraPS_MigrationV3](https://atlassianps.org/docs/JiraPS/about/migration-v3.html)

[Connect-Jira](https://atlassianps.org/docs/JiraPS/commands/Connect-Jira/)

[Get-JiraConnection](https://atlassianps.org/docs/JiraPS/commands/Get-JiraConnection/)

[Select-JiraConnection](https://atlassianps.org/docs/JiraPS/commands/Select-JiraConnection/)

[Disconnect-Jira](https://atlassianps.org/docs/JiraPS/commands/Disconnect-Jira/)

[Add-AtlassianServerConfiguration](https://atlassianps.org/docs/AtlassianPS.Configuration/commands/Add-ServerConfiguration/)

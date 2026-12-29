# PowerShell Development Rules

These rules apply to all `.ps1`, `.psm1`, and `.psd1` files in JiraPS.

## Jira Cloud vs Data Center Compatibility

JiraPS targets both Jira Cloud and Jira Data Center. These are different
products with different API behaviors. Any change to API endpoints, request
bodies, or response handling MUST work on both deployment types.

### User Identity (Critical)

- Cloud uses `accountId` (GDPR removed `username`/`name`)
- Data Center uses `username` / `name`
- If a function uses `?username=` or `@{name=...}`, it only works on DC
- If a function uses `?accountId=` or `@{accountId=...}`, it only works on Cloud
- Correct approach: branch based on deployment type

To find functions that need this branching, search `JiraPS/Public/` for cmdlets that:
- Take a `User`/`Assignee`/`Reporter` parameter, **or**
- Build a request body containing `username`, `name`, `accountId`, or `assignee`/`reporter` keys, **or**
- Call `/rest/api/2/user`, `/rest/api/3/user`, or `/group/member` endpoints

Group/watcher membership cmdlets and `Resolve-JiraUser` are also affected.

### Text Fields (ADF vs Plain Text)

- Cloud v3: description, comment body use Atlassian Document Format (ADF) — JSON with `type: "doc"`
- Data Center: these fields are plain strings or wiki markup
- Sending ADF to DC produces garbled content or API errors
- `ConvertTo-ADF` / `ConvertFrom-ADF` must only be used for Cloud

### Search Endpoint

- Cloud: `POST /rest/api/3/search/jql` (JSON body, token pagination)
- Data Center: `GET /rest/api/2/search` (query params, offset pagination)
- These are NOT interchangeable

### API Version

- Do NOT blindly swap `/rest/api/2/` to `/rest/api/3/`
- Cloud is migrating to v3; Data Center retains full v2 support
- Endpoint version changes must be deployment-aware

### Deployment Detection

- `Get-JiraServerInformation` returns `deploymentType` (`Cloud` or `Server`)
- Use this value to branch Cloud/DC-specific logic

## PowerShell Patterns

### Compact conditional blocks

Prefer inline braces for short, single-statement bodies in `if`/`elseif`/`else` branches and `switch` cases.
Keep the entire conditional on one line when it is short and easy to read.
When it becomes long, put each branch on its own line and align `if`, `elseif`, and `else`.
Keep each short branch body inline.
When branches only select a value for one variable, assign the result of `if`/`elseif`/`else` once.
Use this form for both default/fallback selection and branches that repeat the same assignment target.
Keep separate steps when a later condition normalizes the selected value or a conditional expression would change array or null behavior.

Choose the layout of each body independently.
A short branch can stay inline while another branch expands for a long command, a multiline expression, comments, or multiple statements.
Keep nested control flow expanded.
Do not join statements with semicolons to make a body fit inline.
The only exceptions are a single statement followed by `; break` or `; continue`.

```powershell
$apiVersion = if ($cloud) { '3' } elseif ($server) { '2' } else { '1' }

$apiVersion = if ($deploymentType -eq 'Cloud') { '3' }
elseif ($deploymentType -eq 'Server') { '2' }
else { '1' }

$permissions = if ($PSBoundParameters.ContainsKey('Permission')) { $Permission }
else { $filterObject.FilterPermissions }

if ($item.RestUrl) { $item }
else {
    Get-JiraFilter -Id $item.Id -Connection $requestContext -ErrorAction Stop
}

switch ($deploymentType) {
    'Cloud' { $apiVersion = '3'; break }
    'Server' { $apiVersion = '2'; break }
}

if ($cloud) {
    $apiVersion = '3'
    $userKey = 'accountId'
}
elseif ($server) {
    $apiVersion = '2'
    $userKey = 'username'
}
else {
    $apiVersion = '1'
    $userKey = 'name'
}
```

### Debug and Verbose Messages

Users opt in to messages by stream, so each stream answers one question:

| Stream | Question | Content |
| --- | --- | --- |
| Warning | Do I need to know or act? | Retries, risky input |
| Verbose | What is the command doing? | Each input it processes, each request with status and duration, cache use, choices such as the deployment type |
| Debug | Why did it do that? | Bound parameters, query and header names, field resolution, fallbacks |

- Public commands write `Function started` in `begin` and `Complete` in `end`, so a call that did nothing is still visible, for example with an empty pipeline.
  They trace `$PSBoundParameters` once, in `process`, or in `end` when they take no pipeline input.
  They write `Processing [$(Get-JiraIdentifier $object)]` for each piped input, never the text of an object that can have any type.
  `DiagnosticTraces.Unit.Tests.ps1` checks this.
  Exceptions: `ConvertFrom-AtlassianDocumentFormat` writes none of these, because JiraPS calls it for each returned text, and the other `Convert*` commands write no `Processing`.
- Private functions write no start or end message.
- Every other message contains a runtime value or a decision.
- Write a message to one stream, not both.
- Write per command, input or request, never per object that Jira returns.
- Warnings do not start with the function name.
- Do not pass `-Debug:$false` or `-Verbose:$false` to nested JiraPS commands, because that hides their requests.
- Call `Write-AtlassianDebugMessage` and `Write-AtlassianVerboseMessage` from AtlassianPS.Configuration instead of `Write-Debug` and `Write-Verbose`; they add the function name and time.
  Pass `-Cmdlet` only to write in the name of another function.

```powershell
Write-AtlassianDebugMessage -BoundParameters $PSBoundParameters
Write-AtlassianVerboseMessage "Processing [$_key]"
```

### REST API Calls

Jira REST calls go through private `Invoke-JiraRequest` with the resolved connection context.
Resolve it once in `begin` from the command's optional `-Connection`, and reuse it for every request, nested lookup and page:

```powershell
$requestContext = Resolve-JiraOperationContext -BoundParameters $PSBoundParameters

$parameter = @{
    URI    = "/rest/api/2/issue/$IssueKey"
    Method = "GET"
}
$result = Invoke-JiraRequest -RequestContext $requestContext @parameter
```

### Type Conversion

Use `ConvertTo-*` functions to transform API responses.
Pass optional nested objects directly to converters that accept null input; they return no object for null.
Keep guards when they enforce additional behavior or the converter requires a non-null value:

```powershell
$result = Invoke-JiraRequest -RequestContext $requestContext @parameter
ConvertTo-JiraIssue -InputObject $result
```

### Parameter Patterns

```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory, ValueFromPipeline)]
    [ValidateNotNullOrEmpty()]
    [String]$IssueKey,

    [ArgumentCompleter([AtlassianPS.JiraPS.ConnectionNameCompleter])]
    [Object]$Connection
)
```

### Help & Comments in Public Function Files

Files in `JiraPS/Public/` rely **exclusively** on PlatyPS-generated external help (`docs/en-US/commands/*.md` → `JiraPS-help.xml`). Therefore:

- **No comment-based help.** Do not add `<# .SYNOPSIS ... #>`, `.DESCRIPTION`, `.EXAMPLE`, `.PARAMETER`, `.LINK`, `.NOTES`, `.INPUTS`, or `.OUTPUTS` blocks to public function files.
- **No parameter comments.** Do not add descriptive comments above or beside parameter declarations. Parameter docs belong in the corresponding `docs/en-US/commands/<FunctionName>.md` file.
- **Single help directive only.** The first line inside the function body is `# .ExternalHelp ..\JiraPS-help.xml` — nothing else above or below `param()` describes the cmdlet.
- **`#ToDo:Category` is the exception.** Tracked technical-debt markers (with their context block) may appear next to parameters; nothing else.

When updating a public function's signature, also update `docs/en-US/commands/<FunctionName>.md` (or regenerate it with PlatyPS) so the external help stays in sync.

### Public Cmdlet Responsibilities

Keep public cmdlets thin.
They should usually own parameter-set routing, Cloud/DC endpoint selection, request construction, and cmdlet-specific result semantics.

Cmdlet-specific result semantics means decisions like:
- whether an empty result is acceptable and should simply emit no objects,
- whether a lookup-style miss should write a non-terminating error and continue processing other inputs,
- whether a response is ambiguous and therefore violates the cmdlet contract.

Do not duplicate transport, retry, paging, or generic HTTP error parsing logic in public cmdlets.
That belongs in private `Invoke-JiraRequest` and the existing response and paging helpers.

Do not hand-build typed output objects in public cmdlets.
Return typed objects through `ConvertTo-*` functions.
If an endpoint returns a different wire shape that must be adapted before conversion, prefer a private `Resolve-*` or `ConvertTo-*` helper over inline `PSCustomObject` normalization inside the public cmdlet.

### Error Handling

Use `ThrowError` for terminating module errors.
These are appropriate when the cmdlet cannot continue at all, such as invalid local preconditions, malformed URIs, impossible internal state, or other cases where continuing would be incorrect.

Use `WriteError` for non-terminating cmdlet-level misses where PowerShell callers should still be able to opt into termination with `-ErrorAction Stop`.
Lookup-style misses are the common case.
This matches standard cmdlet behavior such as `Get-Item`, which writes an error by default but becomes terminating under `-ErrorAction Stop`.

Let shared helpers surface transport and server failures.
Do not wrap `Invoke-JiraRequest` in a blanket `try`/`catch` just to restate the same HTTP failure in the public cmdlet.
Only catch in the public cmdlet when you are intentionally translating a lower-level failure into a different cmdlet-level contract.

Prefer ordinary control flow over exceptions for expected misses.
If a "not found" branch is part of normal lookup behavior, set the result or write the non-terminating error directly rather than using `throw`/`catch` as a control-flow shortcut.

## Testing Requirements

- Follow [test selection guidance](../../Tests/README.md#choosing-tests): protect observable contracts and plausible regressions, and remove redundant checks.
- Use Pester 6 syntax
- Public functions: `Tests/Functions/Public/<FunctionName>.Unit.Tests.ps1`
- Private functions: `Tests/Functions/Private/<FunctionName>.Unit.Tests.ps1`
- Use `.template.ps1` files as starting points
- Tests must cover both Cloud and DC response shapes
- Integration tests (live Jira Cloud) live in `Tests/Integration/<Feature>.Integration.Tests.ps1` — see [`Tests/Integration/README.md`](../../Tests/Integration/README.md)

## Running Tests

**IMPORTANT**: Use `Invoke-Pester` directly for focused single unit-test loops.
Use `Invoke-Build -Task Build, Test` as the full-suite validation gate before commit.
Integration tests load the source manifest directly (no build required) but need live Jira Cloud credentials in `.env`.

```powershell
# First time setup (install dependencies)
./Tools/setup.ps1

# Focused unit test loop
Invoke-Pester Tests/Functions/Public/<FunctionName>.Unit.Tests.ps1
Invoke-Pester Tests/Functions/Private/<FunctionName>.Unit.Tests.ps1

# Full suite validation (pre-commit gate)
Invoke-Build -Task Build, Test

# Integration tests (no build needed, requires .env)
Invoke-Build -Task TestIntegration
Invoke-Build -Task TestIntegration -Tag 'Smoke'         # Smoke subset only
Invoke-Build -Task TestIntegration -ThrottleLimit 8     # More parallelism
```

- macOS and Linux contributors cannot run the Windows PowerShell 5.1 lane locally.
- Treat the Windows PowerShell 5.1 CI test job as a required merge gate for every code change.

### Available Build Tasks

| Task | What it does |
|------|--------------|
| `Clean` | Removes `Release/` and test artifacts |
| `Build` | Compiles module into `Release/` (includes Clean) |
| `Test` | Runs unit tests against built module (excludes Integration) |
| `TestIntegration` | Runs integration tests in parallel (no build needed) |
| `TestIntegrationServer` | Starts local Docker Jira DC, runs Server-tagged integration tests, then stops Docker |
| `GenerateExternalHelp` | Generates help XML from `docs/` markdown |
| `Package` | Creates `Release/JiraPS.zip` from the built module |
| `TestPublish` | Dry-runs release packaging checks without publishing |
| `Publish` | Publishes to PowerShell Gallery (release tags only) |

### Common Mistakes

- **Skipping full-suite validation** — always run `Invoke-Build -Task Build, Test` before commit
- **Treating focused `Invoke-Pester` as final validation** — local loops are faster, but full suite is still required
- **Forgetting `./Tools/setup.ps1`** — Missing dependencies (Pester, InvokeBuild, etc.)
- **Running `TestIntegration` without `.env`** — Will fail fast on missing credentials

### CI Failure Triage Runbook

Use [CI Triage Runbook](ci-triage-runbook.md) when lint or Windows PowerShell 5.1 jobs fail.

## Review Checklist

When changing PowerShell files:

1. Does the change work on BOTH Cloud and Data Center?
2. If user identity is involved: is `accountId` used for Cloud and `username`/`name` for DC?
3. If text fields are read/written: is ADF conversion conditional on deployment type?
4. Are tests written/updated?
5. Do tests pass? (`Invoke-Build -Task Build, Test`)
6. If transport/response internals changed: are edge paths covered (request context, session capture, cache branches, paging, and status fallback from exceptions)?
7. If you developed on macOS/Linux: did the Windows PowerShell 5.1 CI lane pass before merge?
8. If CI failed: did you follow the [CI Triage Runbook](ci-triage-runbook.md)?

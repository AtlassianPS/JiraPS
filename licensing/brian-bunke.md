# Brian Bunke’s contribution to JiraPS

**Current source at [`aa1d05b2`](https://github.com/AtlassianPS/JiraPS/tree/aa1d05b200c48e859b04ca524cc5add3b4dc793f).**
The review found no distinctive expression from Brian Bunke’s patch that clearly requires separate MIT permission today.
The behavior and order of two conditions survive, so the history does not establish an independent rewrite.
[Issue #706](https://github.com/AtlassianPS/JiraPS/issues/706) records no consent from Bunke as of 29 December 2026.

## What changed

Git history and GitHub searches for Brian Bunke (`brianbunke`) identified one authored commit and one pull request.
In [#53](https://github.com/AtlassianPS/JiraPS/pull/53), [`ba71fbba`](https://github.com/AtlassianPS/JiraPS/commit/ba71fbba792c4d21eb0d897c520ad009d313628a) made `-Priority` and `-Description` optional in `New-JiraIssue` and added each field only when its value tested true.
The patch addressed [a hidden priority field](https://github.com/AtlassianPS/JiraPS/issues/52) and changed only `PSJira/Public/New-JiraIssue.ps1`.
Bunke also merged [#165](https://github.com/AtlassianPS/JiraPS/pull/165), but the merged test file matches [Oliver Lipkau’s commit](https://github.com/AtlassianPS/JiraPS/commit/02276b6a0b5589e3b9b61fe04c195032ff354e65) byte for byte.

## What survives

The [parent revision](https://github.com/AtlassianPS/JiraPS/blob/11c8a77ca65863a93c81b98af95833010bc1e001/PSJira/Public/New-JiraIssue.ps1#L118-L137) already built the priority ID, assigned the description and conditionally added other fields.
The same file already used `Mandatory = $false` for [other optional parameters](https://github.com/AtlassianPS/JiraPS/blob/11c8a77ca65863a93c81b98af95833010bc1e001/PSJira/Public/New-JiraIssue.ps1#L47-L60).
After the [module rename](https://github.com/AtlassianPS/JiraPS/commit/ed7513e37f3a05d04a2c1e1652e3ca28ded60347), later changes [rebuilt the request](https://github.com/AtlassianPS/JiraPS/commit/86d4a2b1913ec0a843c462f98d7170900230dc2e), [converted rich text](https://github.com/AtlassianPS/JiraPS/commit/748dc82a86051eaf2fcce5727c6b8ffe48df086b) and [added typed priority resolution](https://github.com/AtlassianPS/JiraPS/commit/aa612d2487e6b9052cdf4993d12c2fd8e01771a7).
[The current code](https://github.com/AtlassianPS/JiraPS/blob/aa1d05b200c48e859b04ca524cc5add3b4dc793f/JiraPS/Public/New-JiraIssue.ps1#L114-L135) still checks priority before description and uses the same short PowerShell conditions.
Removing the checks would change how the command handles omitted fields.
Reformatting them would change blame without resolving authorship.

Across 493 tracked files, `git blame --line-porcelain -C -C` credits Bunke with the closing brace on line 132 and blank lines 133 and 135.
The [earlier audit](../LICENSING-PROVENANCE.tsv) counted four lines at `da1c4e85` because the description block still had a separate closing brace.
Following the file history and searching source, tests and documentation found no other distinctive copy of the patch or of Bunke’s [session](https://github.com/AtlassianPS/JiraPS/issues/45#issuecomment-251499165) and [user lookup](https://github.com/AtlassianPS/JiraPS/issues/49) suggestions.

## Historical distribution

Of 50 version tags containing the patch, 13 carry GPLv3 and 37 carry MIT in the repository license.
The two `$props` assignments appear in [v2.0.0](https://github.com/AtlassianPS/JiraPS/blob/364cc025a8d1b65d27c3a525f2b5e4361be6f340/JiraPS/Public/New-JiraIssue.ps1#L106-L112), at the [2017 license change](https://github.com/AtlassianPS/JiraPS/blob/d4352777249b06731d0f33d0703c9d43ead5d447/JiraPS/Public/New-JiraIssue.ps1#L118-L124) and in four MIT-labelled tags.
Those tags are [v2.3.160](https://github.com/AtlassianPS/JiraPS/blob/06390b0c6989ef6034f93e8957d8e3096d736f99/JiraPS/Public/New-JiraIssue.ps1#L118-L124), v2.4.0, v2.4.2 and [v2.4.4](https://github.com/AtlassianPS/JiraPS/blob/1cdc0cbf08ef9b8056ceef839985d78768b4cc0e/JiraPS/Public/New-JiraIssue.ps1#L118-L124).
By [v2.5.0](https://github.com/AtlassianPS/JiraPS/blob/1c96c7926bf86156251c1282a06e4b4e6b1afcba/JiraPS/Public/New-JiraIssue.ps1#L107-L113), both assignments used `$requestBody`.
[Release v2.16](https://github.com/AtlassianPS/JiraPS/blob/93f21956730ea89910763fe302dce805610a1ea2/JiraPS/Public/New-JiraIssue.ps1#L94-L100) still has both checks and simpler assignments than the audited development branch.

The package review covered 16 [PSJira](https://www.powershellgallery.com/packages/PSJira/1.2.5.135) archives from 1.2.5.135 through 1.2.5.276 and all 73 [JiraPS](https://www.powershellgallery.com/packages/JiraPS/2.16.0) archives returned by the PowerShell Gallery on 29 December 2026.
For each archive, the review verified the Gallery’s SHA-512 hash and inspected `New-JiraIssue`.
All retained both checks.
Of the 56 JiraPS archives containing a root MIT license, [2.3.160](https://www.powershellgallery.com/packages/JiraPS/2.3.160), 2.4.0, 2.4.2 and [2.4.4](https://www.powershellgallery.com/packages/JiraPS/2.4.4) shipped both earlier `$props` assignments.
The other 52 used `$requestBody`.

## What remains unresolved

[U.S. Copyright Office guidance](https://www.copyright.gov/register/tx-programs.html) distinguishes original expression from program logic.
[GPLv3 §5(c)](https://github.com/AtlassianPS/JiraPS/blob/ba71fbba792c4d21eb0d897c520ad009d313628a/LICENSE#L222-L228) grants no separate right to relicense covered work under MIT.
The public record reviewed contains no applicable grant or assignment from Bunke, so his consent remains unconfirmed.
A grant from the rights holder could cover MIT distribution within its stated scope.
Legal review can separately assess whether the current source and historical distributions contain protected expression that requires permission under applicable law.
If protected expression remains, an independent implementation could address future versions only.

#requires -modules @{ ModuleName = "Pester"; ModuleVersion = "6.3.0"; MaximumVersion = "6.999" }

BeforeDiscovery {
    . "$PSScriptRoot/Helpers/TestTools.ps1"

    $script:moduleToTest = Initialize-TestEnvironment
    $script:projectRoot = Resolve-ProjectRoot
}

Describe "Help tests" -Tag "Documentation", "Build" {
    BeforeDiscovery {
        # Only test public functions (those that have markdown documentation)
        $script:publicFunctions = (Get-ChildItem "$projectRoot/JiraPS/Public/*.ps1").BaseName

        # Help data is fetched lazily per-cmdlet in BeforeAll below instead of
        # eagerly at discovery. Calling Get-Help for all public cmdlets up
        # front adds the full MAML parsing cost before any tests run.
        $script:commands = Get-Command -Module JiraPS -CommandType Cmdlet, Function |
            Where-Object { $_.Name -in $publicFunctions } |
            ForEach-Object { @{
                    Command     = $_
                    CommandName = $_.Name
                }
            }

        $script:DefaultParams = @(
            'Verbose'
            'Debug'
            'ErrorAction'
            'WarningAction'
            'InformationAction'
            'ErrorVariable'
            'WarningVariable'
            'InformationVariable'
            'OutVariable'
            'OutBuffer'
            'PipelineVariable'
            'ProgressAction'
            'WhatIf'
            'Confirm'
        )
    }

    BeforeAll {
        $script:module = Get-Module JiraPS
    }

    It "explains Cloud authentication in Get-Help without web-only diagrams" {
        $topic = Get-Content -LiteralPath (Join-Path $module.ModuleBase 'en-US/about_JiraPS_Authentication.help.txt') -Raw
        $topic | Should -Match 'Connect-Jira'
        $topic | Should -Match '-ApiToken'
        $topic | Should -Match 'api\.atlassian\.com'
        $topic | Should -Not -Match 'diagrams/|!\['
    }

    Describe "Public Functions" {
        Context "Command <_.CommandName>" -ForEach $commands {
            BeforeDiscovery {
                $script:parameters = $_.Command.Parameters.Keys | Where-Object { $_ -notin $DefaultParams }
            }

            BeforeAll {
                $script:command = $_.Command
                # The first call per cmdlet parses the MAML; sibling contexts below
                # reuse the cached result in both source and Release layouts.
                $script:help = Get-Help $command.Name
            }

            Context "Markdown file for <_.CommandName>" {
                BeforeAll {
                    $script:markdownFile = Resolve-Path "$projectRoot/docs/en-US/commands/$($command.Name).md" -ErrorAction Stop
                }

                It "is described in a markdown file" {
                    $markdownFile | Should -Not -BeNullOrEmpty
                    Test-Path $markdownFile | Should -Be $true
                }

                It "lists each named parameter set and its default marker in syntax" {
                    $markdown = Get-Content -LiteralPath $markdownFile -Raw
                    $syntax = [regex]::Match($markdown, '(?ms)^## SYNTAX\r?\n(.*?)(?=^## |\z)').Groups[1].Value
                    $actual = @([regex]::Matches($syntax, '(?m)^### (.+?)\r?$') | ForEach-Object { $_.Groups[1].Value })
                    $expected = @(
                        $command.ParameterSets | Where-Object Name -NE '__AllParameterSets' | ForEach-Object {
                            $_.Name + $(if ($_.IsDefault) { ' (Default)' })
                        }
                    )
                    $actual.Count | Should -Be $expected.Count
                    if ($expected.Count -gt 0) { @($actual | Sort-Object) | Should -Be @($expected | Sort-Object) }
                }

                It "preserves positional binding and ShouldProcess switches in syntax" {
                    $markdown = Get-Content -LiteralPath $markdownFile -Raw
                    $syntax = [regex]::Match($markdown, '(?ms)^## SYNTAX\r?\n(.*?)(?=^## |\z)').Groups[1].Value
                    foreach ($parameterSet in $command.ParameterSets) {
                        $setSyntax = if ($parameterSet.Name -eq '__AllParameterSets') { $syntax }
                        else {
                            $pattern = '(?ms)^### ' + [regex]::Escape($parameterSet.Name) + '(?: \(Default\))?\r?\n(.*?)(?=^### |\z)'
                            [regex]::Match($syntax, $pattern).Groups[1].Value
                        }
                        foreach ($parameter in $parameterSet.Parameters) {
                            if ($parameter.Position -ge 0 -or $parameter.Name -in @('WhatIf', 'Confirm')) {
                                $setSyntax | Should -Match ('\[-' + [regex]::Escape($parameter.Name) + '\]')
                            }
                        }
                    }
                }

                It "uses resolved positions in parameter metadata" {
                    $markdown = Get-Content -LiteralPath $markdownFile -Raw
                    $sections = [regex]::Matches($markdown, '(?ms)^### -(\S+)\r?\n(.*?)(?=^### |^## |\z)')
                    foreach ($section in $sections) {
                        if ($section.Groups[2].Value -notmatch '(?m)^Parameter Sets:') { continue }
                        $name = $section.Groups[1].Value
                        $positions = @(
                            $command.ParameterSets.Parameters | Where-Object Name -EQ $name | ForEach-Object {
                                if ($_.Position -ge 0) { [String]$_.Position } else { 'Named' }
                            } | Sort-Object -Unique
                        )
                        $positions.Count | Should -Be 1
                        $documented = [regex]::Match($section.Groups[2].Value, '(?m)^Position: (.+?)\r?$').Groups[1].Value
                        $documented | Should -Be $positions[0]
                    }
                }

                It "names only existing commands and parameters in its examples" {
                    $markdown = Get-Content -LiteralPath $markdownFile -Raw
                    $examples = [regex]::Match($markdown, '(?ms)^## EXAMPLES\r?\n(.*?)(?=^## |\z)').Groups[1].Value
                    $codeBlocks = [regex]::Matches($examples, '(?ms)^```powershell\r?\n(.*?)^```')
                    $codeBlocks.Count | Should -BeGreaterThan 0

                    $invalid = foreach ($codeBlock in $codeBlocks) {
                        $ast = [ScriptBlock]::Create($codeBlock.Groups[1].Value).Ast
                        foreach ($call in $ast.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true)) {
                            $name = $call.GetCommandName()
                            if ($name -notlike '*-Jira*') { continue }

                            $target = Get-Command -Name $name -Module JiraPS -ErrorAction Ignore
                            if (-not $target) { $name; continue }

                            foreach ($element in $call.CommandElements) {
                                if ($element -isnot [Management.Automation.Language.CommandParameterAst]) { continue }
                                try { $null = $target.ResolveParameter($element.ParameterName) }
                                catch { "$name -$($element.ParameterName)" }
                            }
                        }
                    }
                    $invalid | Should -BeNullOrEmpty
                }

                It "does not have Comment-Based Help" {
                    # We use .EXAMPLE, as we test this extensivly and it is never auto-generated
                    $command.Definition | Should -Not -BeNullOrEmpty
                    $pattern = [regex]::Escape(".EXAMPLE")

                    $command.Definition | Should -Not -Match "^\s*$pattern"
                }

                It "has no platyPS template artifacts" {
                    $markdownFile | Should -Not -BeNullOrEmpty
                    $markdownFile | Should -Not -FileContentMatch '\{\{.*?\}\}'
                }

                It "has a valid online version" {
                    $pattern = [regex]::Escape("https://atlassianps.org/docs/JiraPS/commands/$($command.Name)/")

                    $markdownFile | Should -FileContentMatch $pattern
                }

                It "defines the frontmatter for the homepage" {
                    $markdownFile | Should -Not -BeNullOrEmpty
                    $markdownFile | Should -FileContentMatch "Module Name: JiraPS"
                    $markdownFile | Should -FileContentMatchExactly "layout: documentation"
                    $markdownFile | Should -FileContentMatch "permalink: /docs/JiraPS/commands/$($command.Name)/"
                }
            }

            Context "Help for <_.CommandName>" {
                It "has a synopsis" {
                    $help.Synopsis | Should -Not -BeNullOrEmpty
                }

                It "has a syntax" {
                    $help.syntax | Should -Not -BeNullOrEmpty
                }

                It "has a generated syntax entry for every parameter set" {
                    @($help.syntax.syntaxItem).Count | Should -Be $command.ParameterSets.Count
                }

                It "has a description" {
                    $help.Description.Text -join '' | Should -Not -BeNullOrEmpty
                }

                It "has examples" {
                    ($help.Examples.Example | Select-Object -First 1).Code | Should -Not -BeNullOrEmpty
                }

                It "has desciptions for all examples" {
                    foreach ($example in ($help.Examples.Example)) {
                        $example.remarks.Text | Should -Not -BeNullOrEmpty
                    }
                }

                It "has at least as many examples as ParameterSets" {
                    ($help.Examples.Example | Measure-Object).Count | Should -BeGreaterOrEqual $command.ParameterSets.Count
                }

                It "has a link to the 'Online Version'" {
                    # PlatyPS 1.0 uses "Online Version" without colon, older versions used "Online Version:"
                    [Uri]$onlineLink = ($help.relatedLinks.navigationLink | Where-Object { $_.linkText -match "^Online Version:?$" }).Uri

                    $onlineLink.Authority | Should -Be "atlassianps.org"
                    $onlineLink.Scheme | Should -Be "https"
                    $onlineLink.PathAndQuery | Should -Be "/docs/JiraPS/commands/$($command.Name)/"
                }

                It "has a valid HelpUri" -Skip { #TODO: Fix HelpUri generation
                    $command.HelpUri | Should -Not -BeNullOrEmpty
                    $pattern = [regex]::Escape("https://atlassianps.org/docs/JiraPS/commands/$($command.Name)")

                    $command.HelpUri | Should -Match $pattern
                }

                It "does not list Object[] / System.Object[] as a pipeline INPUT type" {
                    $inputNames = @($help.inputTypes.inputType) | Where-Object { $_ } | ForEach-Object {
                        if ($_.type -and $_.type.name) { ($_.type.name -as [String]).Trim() }
                    }
                    foreach ($n in $inputNames) {
                        $n | Should -Not -Match '^(System\.)?Object\[\]$' -Because "Object[] / System.Object[] in INPUTS is PlatyPS introspection noise from Object[] parameters tagged with [PSTypeName('JiraPS.X')]; use the JiraPS.<Type> heading instead"
                    }
                }

                It "does not emit mangled input/output type names" {
                    # Regression guard for PlatyPS 1.0's Markdig-based heading parser:
                    # malformed `### [...]` headings have produced single-character names
                    # ('[', ']'), Markdig internal class names (Markdig.Syntax.Inlines.*),
                    # and stray legacy `<TODO>` placeholders that leak into Get-Help.
                    $typeNames = @(
                        @($help.inputTypes.inputType) +
                        @($help.returnValues.returnValue)
                    ) | Where-Object { $_ } | ForEach-Object {
                        if ($_.type -and $_.type.name) { ($_.type.name -as [String]).Trim() }
                    }
                    foreach ($typeName in $typeNames) {
                        if ([string]::IsNullOrEmpty($typeName)) { continue }
                        $typeName | Should -Not -Match '^[\[\]]$' -Because "type names should never be a stray bracket character"
                        $typeName.Length | Should -BeGreaterThan 1 -Because "single-character type names indicate a parser regression in INPUTS/OUTPUTS"
                        $typeName | Should -Not -Match '^Markdig\.' -Because "Markdig parser internals must never appear as type names; check the markdown heading for malformed brackets"
                        $typeName | Should -Not -Match '^<' -Because "legacy '<TODO>' placeholder headings must be replaced with real type names"
                    }
                }

                # It "does not define parameter position for functions with only one ParameterSet" {
                #     if ($command.ParameterSets.Count -eq 1) {
                #         $command.Parameters.Keys | Foreach-Object {
                #             $command.Parameters[$_].ParameterSets.Values.Position | Should -BeLessThan 0
                #         }
                #     }
                # }
            }

            Context "Parameter for <_.CommandName>" {
                Context "Parameter: <_>" -ForEach $parameters -AllowNullOrEmptyForEach {
                    BeforeAll {
                        $script:parameterName = $_
                        $script:parameterCode = $command.Parameters[$parameterName]
                        $script:parameterHelp = $help.Parameters.Parameter | Where-Object Name -EQ $parameterName
                    }

                    It "has a description" {
                        $parameterHelp.Description.Text | Should -Not -BeNullOrEmpty
                    }

                    It "has a mandatory flag" {
                        $isMandatory = $parameterCode.ParameterSets.Values.IsMandatory -contains "True"

                        $command | Should -HaveParameter $parameterName -Mandatory:$isMandatory
                        $parameterHelp.Required | Should -BeLike $isMandatory.ToString()
                    }

                    It "matches the type of the parameter in code and help" {
                        $codeType = $parameterCode.ParameterType.Name
                        $elementType = if ($parameterCode.ParameterType.IsArray) { $parameterCode.ParameterType.GetElementType() }
                        else { $parameterCode.ParameterType }
                        if ($elementType.Namespace -in @('AtlassianPS.JiraPS', 'AtlassianPS')) {
                            $codeType = $parameterCode.ParameterType.FullName
                            $markdown = Get-Content -LiteralPath "$projectRoot/docs/en-US/commands/$($command.Name).md" -Raw
                            $sectionPattern = '(?ms)^### -' + [regex]::Escape($parameterName) + '\r?\n(.*?)(?=^### |^## |\z)'
                            $parameterSection = [regex]::Match($markdown, $sectionPattern).Groups[1].Value
                            $markdownType = [regex]::Match($parameterSection, '(?m)^Type: (.+?)\r?$').Groups[1].Value
                            $markdownType | Should -Be $codeType
                            $syntax = [regex]::Match($markdown, '(?ms)^## SYNTAX\r?\n(.*?)(?=^## |\z)').Groups[1].Value
                            $syntaxPattern = '(?i)-' + [regex]::Escape($parameterName) + '\]?\s+<([^>]+)>'
                            $syntaxTypes = @([regex]::Matches($syntax, $syntaxPattern) | ForEach-Object { $_.Groups[1].Value })
                            $syntaxTypes.Count | Should -BeGreaterThan 0
                            foreach ($syntaxType in $syntaxTypes) {
                                $syntaxType | Should -Be $codeType
                            }
                        }
                        # Parameters decorated with [PSTypeName(...)] surface as
                        # Object / Object[] at the binder level. Prefer the
                        # PSTypeName for the user-facing type (which is what the
                        # markdown / Get-Help advertises). Match both the scalar
                        # and array forms.
                        if ($codeType -eq "Object" -or $codeType -eq "Object[]") {
                            $psTypeAttr = $parameterCode.Attributes | Where-Object { $_ -is [System.Management.Automation.PSTypeNameAttribute] } | Select-Object -First 1
                            if ($psTypeAttr) {
                                # PSTypeName always carries the scalar form;
                                # preserve the [] suffix when the binder reports
                                # an array parameter so we line up with the
                                # array form advertised in the markdown.
                                $codeType = $psTypeAttr.PSTypeName
                                if ($parameterCode.ParameterType.IsArray -and $codeType -notmatch '\[\]$') { $codeType += '[]' }
                            }
                        }
                        $helpType = if ($parameterHelp.parameterValue) { $parameterHelp.parameterValue.Trim() }
                        elseif ($parameterHelp.type.name) { $parameterHelp.type.name.Trim() }
                        if ($helpType -eq "PSCustomObject") { $helpType = "PSObject" }
                        # PlatyPS 1.0 uses "Switch" instead of "SwitchParameter"
                        if ($helpType -eq "Switch") { $helpType = "SwitchParameter" }

                        $helpType | Should -Be $codeType
                    }

                    It "preserves alias metadata in help" {
                        # Regression guard for the PlatyPS 1.0 MAML round-trip dropping every
                        # parameter's alias attribute. Compare reflected aliases against help.
                        $codeAliases = @($parameterCode.Aliases | Sort-Object)
                        $helpAliasField = ([String]$parameterHelp.aliases).Trim()
                        $helpAliases = @()
                        if ($helpAliasField -and $helpAliasField -ne 'None' -and $helpAliasField -ne 'none') {
                            $helpAliases = @($helpAliasField -split '[,\s]+' | Where-Object { $_ } | Sort-Object)
                        }

                        $helpAliases.Count | Should -Be $codeAliases.Count
                        if ($codeAliases.Count -gt 0) {
                            $helpAliases | Should -Be $codeAliases -Because "every alias declared on the parameter must be reachable through Get-Help"
                        }
                    }

                    It "preserves pipeline input flag in help" {
                        # Regression guard for the PlatyPS 1.0 round-trip dropping the
                        # pipelineInput attribute (every parameter ended up with "false").
                        $byValue = $parameterCode.ParameterSets.Values.ValueFromPipeline -contains $true
                        $byProperty = $parameterCode.ParameterSets.Values.ValueFromPipelineByPropertyName -contains $true
                        $codeAcceptsPipeline = $byValue -or $byProperty

                        $helpField = ($parameterHelp.pipelineInput -as [String]).Trim()
                        $helpAcceptsPipeline = $helpField -match '^[Tt]rue'

                        $helpAcceptsPipeline | Should -Be $codeAcceptsPipeline -Because "Get-Help must reflect the actual pipeline-input behaviour declared by [Parameter()]"
                    }
                }

                It "does not have parameters that are not in the code" {
                    $parameter = @()
                    if ($help.Parameters | Get-Member -Name Parameter) {
                        $parameter = $help.Parameters.Parameter.Name | Sort-Object -Unique
                    }

                    foreach ($helpParm in $parameter) {
                        $command.Parameters.Keys | Should -Contain $helpParm
                    }
                }

                It "documents every public parameter exposed by the code" {
                    $documented = @()
                    if ($help.Parameters | Get-Member -Name Parameter) { $documented = @($help.Parameters.Parameter.Name) }

                    foreach ($paramName in $command.Parameters.Keys) {
                        if ($paramName -in $DefaultParams) { continue }
                        $documented | Should -Contain $paramName -Because "every public parameter must be documented in docs/en-US/commands/$($command.Name).md"
                    }
                }
            }
        }
    }

    #region Classes
    <# foreach ($class in $classes) {
        Context "Classes $($class.BaseName) Help" {

            It "is described in a markdown file" {
                $class.FullName | Should -Not -BeNullOrEmpty
                Test-Path $class.FullName | Should -Be $true
            }

            It "has no platyPS template artifacts" {
                $class.FullName | Should -Not -BeNullOrEmpty
                $class.FullName | Should -Not -FileContentMatch '{{.*}}'
            }

            It "defines the frontmatter for the homepage" {
                $class.FullName | Should -Not -BeNullOrEmpty
                $class.FullName | Should -FileContentMatch "Module Name: JiraPS"
                $class.FullName | Should -FileContentMatchExactly "layout: documentation"
                $class.FullName | Should -FileContentMatch "permalink: /docs/JiraPS/classes/$($class.BaseName)/"
            }
        }
    }

    Context "Missing classes" {
        It "has a documentation file for every class" {
            foreach ($class in ([AtlassianPS.ServerData].Assembly.GetTypes() | Where-Object IsClass)) {
                $classes.BaseName | Should -Contain $class.FullName
            }
        }
    } #>
    #endregion Classes

    #region Enumerations
    <# foreach ($enum in $enums) {
        Context "Enumeration $($enum.BaseName) Help" {

            It "is described in a markdown file" {
                $enum.FullName | Should -Not -BeNullOrEmpty
                Test-Path $enum.FullName | Should -Be $true
            }

            It "has no platyPS template artifacts" {
                $enum.FullName | Should -Not -BeNullOrEmpty
                $enum.FullName | Should -Not -FileContentMatch '{{.*}}'
            }

            It "defines the frontmatter for the homepage" {
                $enum.FullName | Should -Not -BeNullOrEmpty
                $enum.FullName | Should -FileContentMatch "Module Name: JiraPS"
                $enum.FullName | Should -FileContentMatchExactly "layout: documentation"
                $enum.FullName | Should -FileContentMatch "permalink: /docs/JiraPS/enumerations/$($enum.BaseName)/"
            }
        }
    }

    Context "Missing enumerations" {
        It "has a documentation file for every enumeration" {
            foreach ($enum in ([AtlassianPS.ServerData].Assembly.GetTypes() | Where-Object IsEnum)) {
                $enums.BaseName | Should -Contain $enum.FullName
            }
        }
    } #>
    #endregion Enumerations
}

Describe 'Domain parameter documentation' -Tag Documentation, Build {
    It 'keeps common parameters available in command and setup completion' {
        $commandNames = @($commands.Command.Name) + "& '$projectRoot/Tools/setup.ps1'"
        foreach ($commandName in $commandNames) {
            $inputScript = "$commandName -"
            $completion = TabExpansion2 -InputScript $inputScript -CursorColumn $inputScript.Length
            $completion.CompletionMatches.CompletionText | Should -Contain '-Verbose' -Because "$commandName should expose diagnostic parameters in completion"
            $completion.CompletionMatches.CompletionText | Should -Contain '-Debug'
        }
    }

    It 'omits empty command aliases sections from markdown' {
        foreach ($command in $commands.Command) {
            $markdown = Get-Content -LiteralPath "$projectRoot/docs/en-US/commands/$($command.Name).md" -Raw
            $markdown | Should -Not -Match '(?m)^## ALIASES\r?\n\s*(?=^## |\z)' -Because "$($command.Name) should omit an aliases section when it has no content"
        }
    }

    It 'preserves accepted parameter values in generated help' {
        foreach ($command in $commands.Command) {
            foreach ($parameter in $command.Parameters.Values) {
                if ($parameter.Name -in $DefaultParams) { continue }
                $expected = @($parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object ValidValues)
                $parameterType = if ($parameter.ParameterType.IsArray) { $parameter.ParameterType.GetElementType() } else { $parameter.ParameterType }
                if ($expected.Count -eq 0 -and $parameterType.IsEnum) { $expected = @([Enum]::GetNames($parameterType)) }
                if ($expected.Count -eq 0) { continue }

                $parameterHelp = Get-Help $command.Name -Parameter $parameter.Name
                $actual = @($parameterHelp.parameterValueGroup.parameterValue | Where-Object { $_ })
                $actual.Count | Should -Be $expected.Count -Because "$($command.Name) -$($parameter.Name) must list every accepted value"
                @($actual | Sort-Object) | Should -Be @($expected | Sort-Object)
            }
        }
    }

    It 'describes <CommandName> -<ParameterName> as a domain field' -ForEach @(
        @{ CommandName = 'Find-JiraFilter'; ParameterName = 'Name'; Entity = 'filter' }
        @{ CommandName = 'New-JiraFilter'; ParameterName = 'Name'; Entity = 'filter' }
        @{ CommandName = 'Set-JiraFilter'; ParameterName = 'Name'; Entity = 'filter' }
        @{ CommandName = 'Get-JiraVersion'; ParameterName = 'Name'; Entity = 'version' }
        @{ CommandName = 'New-JiraVersion'; ParameterName = 'Name'; Entity = 'version' }
        @{ CommandName = 'Set-JiraVersion'; ParameterName = 'Name'; Entity = 'version' }
        @{ CommandName = 'Get-JiraVersion'; ParameterName = 'Version'; Entity = 'version' }
        @{ CommandName = 'Get-JiraPriority'; ParameterName = 'Id'; Entity = 'priority' }
        @{ CommandName = 'Get-JiraIssueLink'; ParameterName = 'IssueLink'; Entity = 'IssueLink' }
    ) {
        $description = ((Get-Help $CommandName -Parameter $ParameterName).Description.Text -join ' ')

        $description | Should -Not -Match '\bconnection\b'
        if ($CommandName -ne 'Find-JiraFilter') { $description | Should -Match $Entity }
        else {
            $description | Should -Match 'case-insensitive partial match'
            $description | Should -Match 'exact match'
        }
    }

    It 'lists every exported command in the command index' {
        $index = Get-Content -LiteralPath "$projectRoot/docs/en-US/commands/index.md" -Raw
        foreach ($command in (Get-Command -Module JiraPS -CommandType Function)) {
            $index | Should -Match ([regex]::Escape('`' + $command.Name + '`'))
        }
    }
}

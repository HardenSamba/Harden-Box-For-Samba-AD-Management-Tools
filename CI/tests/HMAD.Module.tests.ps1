#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# HMAD as one module: its manifest, its license and credits, and what it exports of its three
# sources (Code/ from HGPM, OADUC/Code/ from OADUC, Code/HMAD/ its own).
BeforeAll {
    $Root = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
    $ModuleManifest = Join-Path $Root 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
    $Sources = 'Code', (Join-Path 'OADUC' 'Code') | ForEach-Object { Get-ChildItem -LiteralPath (Join-Path $Root $_) -Recurse -File -Filter '*.ps1' }
}

Describe 'HMAD, one module' {
    It 'Targets PowerShell 7.4+ Core' {
        $Manifest = Test-ModuleManifest -Path $ModuleManifest
        $Manifest.PowerShellVersion | Should -Be ([version]'7.4')
        $Manifest.CompatiblePSEditions | Should -Be @('Core')
    }

    It 'Exports the function of each file of the folders Public, and nothing else' {
        $Public = @($Sources | Where-Object { $_.Directory.Name -eq 'Public' } | ForEach-Object BaseName | Sort-Object)
        $Module = Get-Module HMAD
        @($Module.ExportedFunctions.Keys | Sort-Object) | Should -Be $Public
        $Module.ExportedVariables.Count | Should -Be 0
        $Module.ExportedCmdlets.Count | Should -Be 0
    }

    It 'Defines each function and each class once: the build would keep the last one of a name' {
        $Names = @($Sources | ForEach-Object { [regex]::Matches((Get-Content -LiteralPath $_.FullName -Raw), '(?m)^(?:function|class|enum) ([\w-]+)') | ForEach-Object { $_.Groups[1].Value } })
        $Names.Count | Should -BeGreaterThan 1000
        @($Names | Group-Object | Where-Object Count -GT 1 | ForEach-Object { $_.Name }) | Should -BeNullOrEmpty
    }

    It 'Sets the variables of the module once' {
        $Set = @($Sources | ForEach-Object { [regex]::Matches((Get-Content -LiteralPath $_.FullName -Raw), '(?m)^\$script:(\w+)\s*=') | ForEach-Object { $_.Groups[1].Value } })
        @($Set | Group-Object | Where-Object Count -GT 1 | ForEach-Object { $_.Name }) | Should -BeNullOrEmpty
    }

    It 'Does not use the member form of ForEach-Object: under -WhatIf it gives nothing' {
        $Used = foreach ($Source in $Sources) {
            $Ast = [System.Management.Automation.Language.Parser]::ParseFile($Source.FullName, [ref]$null, [ref]$null)
            $Ast.FindAll({
                    param($Node)
                    $Node -is [System.Management.Automation.Language.CommandAst] -and $Node.GetCommandName() -in 'ForEach-Object', '%' -and
                    $Node.CommandElements.Count -gt 1 -and $Node.CommandElements[1] -is [System.Management.Automation.Language.StringConstantExpressionAst]
                }, $true) | ForEach-Object { "$($Source.Name):$($_.Extent.StartLineNumber) $($_.Extent.Text)" }
        }
        $Used | Should -BeNullOrEmpty
    }

    It 'Names the module of a command that Microsoft has too: inside HMAD, New-GPO is the one of HMAD or of RSAT' {
        $Used = foreach ($Source in $Sources) {
            $Ast = [System.Management.Automation.Language.Parser]::ParseFile($Source.FullName, [ref]$null, [ref]$null)
            $Ast.FindAll({ param($Node) $Node -is [System.Management.Automation.Language.CommandAst] -and $Node.GetCommandName() -cmatch '^[A-Z][a-z]+-(GP|AD)[A-Z][a-zA-Z]+$' }, $true) |
                ForEach-Object { "$($Source.Name):$($_.Extent.StartLineNumber) $($_.GetCommandName())" }
        }
        $Used | Should -BeNullOrEmpty
    }

    It 'Points to this repository, its license and its changes' {
        $Data = (Import-PowerShellDataFile -Path $ModuleManifest).PrivateData.PSData
        foreach ($Name in 'ProjectUri', 'LicenseUri', 'IconUri', 'ReleaseNotes') {
            $Data.$Name | Should -Match '^https://(github|raw\.githubusercontent)\.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools' -Because $Name
        }
        $Data.Tags | Should -Contain 'PSEdition_Core'
    }

    It 'Keeps the Apache License 2.0 and the credits of HGPM, PSGPOTools and OADUC' {
        (Get-Content -LiteralPath (Join-Path $Root 'LICENSE') -Raw) | Should -Match 'Apache License\s+Version 2\.0'
        $Notice = Get-Content -LiteralPath (Join-Path $Root 'NOTICE') -Raw
        $Notice | Should -BeLike '*HGPM (PSGPOTools)*Copyright 2019-2026 JM2K69*'
        $Notice | Should -BeLike '*Copyright (c) 2020 NicolasB*'
        $Notice | Should -BeLike '*OADUC (Open Active Directory Users and Computers)*Copyright 2026 JM2K69*'
        $Notice | Should -BeLike '*What HMAD changed in them*'
    }

    It 'Pins the same Avalonia runtime for the windows of the GPOs and for those of the directory' {
        $Pinned = foreach ($Folder in @('Resources'), @('OADUC', 'Resources')) { (Get-FileHash -LiteralPath (Join-Path $Root 'HMAD' @Folder 'AvaloniaPackages.json')).Hash }
        $Pinned[1] | Should -Be $Pinned[0] -Because 'CI/Update-AvaloniaFiles.ps1 writes both'
    }

    It 'Has a section of CHANGELOG.md for its version, which the release publishes' {
        $Data = Import-PowerShellDataFile -Path $ModuleManifest
        $Prerelease = "$($Data.PrivateData.PSData.Prerelease)".Trim()
        $Heading = '## {0}{1}' -f $Data.ModuleVersion, $(if ($Prerelease) { " - $Prerelease" })
        @(Get-Content -LiteralPath (Join-Path $Root 'CHANGELOG.md')) | Should -Contain $Heading -Because 'CI/04_Publish.ps1 refuses a version without its notes'
    }
}

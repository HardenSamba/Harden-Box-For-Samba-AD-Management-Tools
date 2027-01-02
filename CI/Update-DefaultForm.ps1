<#
    .SYNOPSIS
        Writes HMAD/Resources/Forms.default.json: every form of HMAD as it is, in a Forms.json.
    .DESCRIPTION
        The file to start from for the administrators (docs/en/features/forms.md), written by
        Export-HMADForm: each form with its tabs in their order, each field with its tab, its label in
        English and in French. HMAD does not read it, and it changes nothing when it is given to a domain.

        Run it after a change of a form: a field, a tab or a label in Code/HMAD/Private/HMADFormCatalog.ps1, or
        its text in French (the build first: CI/03_Build.ps1). The tests (HMAD.FormDefault.tests.ps1) check that
        the file is the one of the forms, and that it changes nothing in any of them.
    .PARAMETER OutputPath
        The file to write, instead of the one of the repository (for the tests).
    .EXAMPLE
        ./CI/03_Build.ps1; ./CI/Update-DefaultForm.ps1
#>
[CmdletBinding()]
param([string]$OutputPath)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'HMAD' 'HMAD.psd1') -Force
if (-not (Get-Command -Name Export-HMADForm -Module HMAD -ErrorAction Ignore)) { throw 'No command: the module is not built (CI/03_Build.ps1). The file is not written.' }
if (-not $OutputPath) { $OutputPath = Join-Path $root 'HMAD' 'Resources' 'Forms.default.json' }
$file = Export-HMADForm -Path $OutputPath -Force
# Checked as a domain would.
$wrong = @(Test-HMADForm -Path $file.FullName | Where-Object { -not $_.IsValid })
if ($wrong.Count) { throw "The file is not valid: $(@($wrong | ForEach-Object { "$($_.Name): $($_.Problem)" }) -join '; ')" }
Write-Host "$($file.FullName): $(@(Get-HMADForm).Count) forms."

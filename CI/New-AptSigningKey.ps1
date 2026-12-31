#Requires -Version 7.4
<#
.SYNOPSIS
    Makes the key that signs the APT repository of HMAD, and gives it to the Documentation workflow.
.DESCRIPTION
    Run once, by an administrator of the repository on GitHub, where gh is signed in (gh auth login):
    - the environment apt of the repository, which serves the default branch only: the workflow of
      another branch, or of a pull request, cannot read the key;
    - the private key, in the secret APT_SIGNING_KEY of this environment. It is made in a temporary
      folder, never shown, and kept nowhere else;
    - the public key, in CI/debian/hardensamba-hmad.asc, to commit: the repository is published once
      it is on the default branch, and signed with this key only.

    The computers that install HMAD trust the public key they downloaded, for this repository only: with
    another one, each of them has to download it again. So the key never expires (nobody could extend
    it, the secret cannot be read back), and the command refuses to replace it.
.PARAMETER Repository
    The repository on GitHub.
.EXAMPLE
    ./CI/New-AptSigningKey.ps1
#>
[CmdletBinding()]
param(
    [string]$Repository = 'HardenSamba/Harden-Box-For-Samba-AD-Management-Tools'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$environment = 'apt'
$secret = 'APT_SIGNING_KEY'
$identity = 'HardenSamba HMAD APT repository'
$publicKey = Join-Path $PSScriptRoot 'debian' 'hardensamba-hmad.asc'

foreach ($command in 'gh', 'gpg', 'gpgconf') {
    if (-not (Get-Command -Name $command -CommandType Application -ErrorAction Ignore)) { throw "$command is missing." }
}
if (Test-Path -LiteralPath $publicKey) { throw "$publicKey is there: the repository has its key." }
$branch = gh api "repos/$Repository" --jq .default_branch
# A secret of the repository is read by the workflow of any branch.
if (@(gh secret list --repo $Repository --json name --jq '.[].name') -contains $secret) { throw "$Repository has a secret $secret that the workflows of every branch can read: delete it first (gh secret delete $secret --repo $Repository)." }

# The environment, for the default branch only.
@{ deployment_branch_policy = @{ protected_branches = $false; custom_branch_policies = $true } } | ConvertTo-Json |
    gh api --silent --method PUT "repos/$Repository/environments/$environment" --input -
$policies = @(gh api "repos/$Repository/environments/$environment/deployment-branch-policies" --jq '.branch_policies[].name')
if ($policies -notcontains $branch) { gh api --silent --method POST "repos/$Repository/environments/$environment/deployment-branch-policies" -f "name=$branch" -f type=branch }
if (@(gh secret list --repo $Repository --env $environment --json name --jq '.[].name') -contains $secret) { throw "The environment $environment of $Repository has a secret $secret already: the repository has its key." }

$former = $env:GNUPGHOME
$env:GNUPGHOME = Join-Path ([System.IO.Path]::GetTempPath()) "hmad-key-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -ItemType Directory -Path $env:GNUPGHOME
try {
    if (-not $IsWindows) { chmod 700 $env:GNUPGHOME }
    gpg --batch --quiet --passphrase '' --quick-generate-key $identity rsa4096 sign never 2>$null
    $fingerprint = @(gpg --batch --with-colons --list-secret-keys 2>$null | Where-Object { $_ -like 'fpr:*' } | ForEach-Object { ($_ -split ':')[9] })[0]
    gpg --batch --armor --export-secret-keys $fingerprint | gh secret set $secret --repo $Repository --env $environment
    [System.IO.File]::WriteAllText($publicKey, ((gpg --batch --armor --export $fingerprint) -join "`n") + "`n")
} finally {
    gpgconf --kill all
    Remove-Item -LiteralPath $env:GNUPGHOME -Recurse -Force
    $env:GNUPGHOME = $former
}

Write-Host "The key of the APT repository: $fingerprint"
Write-Host "Its private part is in the secret $secret of the environment $environment of $Repository. Commit $publicKey, and write the fingerprint in the documentation (installation)."

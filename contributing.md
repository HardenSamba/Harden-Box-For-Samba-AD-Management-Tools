# Contributing

Thanks for taking the time to contribute. HMAD changes the Group Policy and the directory of real domains,
often with the rights of a Tier 0 account: every change is reviewed with that in mind.

## Code of Conduct

This project follows its [code of conduct](code-of-conduct.md).

## Reporting a bug

Check the [issues](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/issues) first, then open one with the
bug report template. What helps most:

- the version of the module (or the commit), of PowerShell (`$PSVersionTable`) and of the system;
- the domain controller: **Samba AD** (its version, `samba -V`) or **Windows Server** (its version);
- the console runs on Windows or Linux, with which account (an administrator, a delegated Tier 1);
- the exact steps, the command or the action of the console, and the whole error
  (`$Error[0] | Format-List * -Force` gives its stack);
- what you expected instead.

Remove what is private (names, SIDs, addresses) from logs and screenshots, and say where you did.

A security issue is not reported in an issue: see [SECURITY.md](SECURITY.md).

HMAD is a fork of [HGPM](https://github.com/JM2K69/PSGPOTools) and [OADUC](https://github.com/JM2K69/OADUC):
report here what you see in HMAD, even in the code that comes from them.

## Suggesting a feature

Open an issue with the feature request template: what you need to do, how you do it today (GPMC,
AGPM, Active Directory Users and Computers, a script), and how it would work on Samba AD and on Windows AD.

## Code

### The constraints of the project

- **PowerShell 7.4+ and Avalonia only**: no WPF, no Windows PowerShell 5.1, no compiled .NET code.
- **Windows and Linux**, **Samba AD and Windows AD**: a feature works on all four, or says clearly
  where it does not.
- **The rights are those of the domain**: the console never decides alone what an account may do;
  it reads the rights the domain gives, and the domain controller refuses the rest.
- **Fail closed**: when something cannot be checked, the console refuses rather than risk a GPO
  that applies to everyone.

### Build and tests

The sources are in three places, each with its classes, its private and its public functions:

- `Code/` (`Classes`, `Functions/Private`, `Functions/Public`): the Group Policy, from HGPM;
- `OADUC/Code/`: the directory, from OADUC, in the same folders;
- `Code/HMAD/` (`Private`, `Public`...): what HMAD adds, the window of `Start-HMAD`, the central store
  proposed, the commands named as those of the modules GroupPolicy and ActiveDirectory.

The files that come from HGPM and OADUC keep their paths and their names, so that what these projects
publish can still be merged: change in them what must be, and put what is new in `Code/HMAD/`.
`CI/03_Build.ps1` concatenates the three into `HMAD/HMAD.psm1`, which is not versioned: always edit the
sources, then build. A function or a class has one name in the whole module: the build stops on two.

```powershell
pwsh -File CI/03_Build.ps1
pwsh -File CI/Get-AdmxSource.ps1                                 # once: the ADMX files of Windows the tests read
pwsh -File CI/Invoke-Tests.ps1                                   # every test (Pester 5.5+)
pwsh -File CI/Invoke-Tests.ps1 -Path CI/tests/PSGPOTools.Backup.tests.ps1
pwsh -File CI/Invoke-Tests.ps1 -Path OADUC/CI/tests              # those of the directory
'./Code', './OADUC/Code' | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 }   # no error, no warning
```

The GUI tests open the real windows; they are skipped when the Avalonia runtime is not installed
(`HMAD/Avalonia/Get-AvaloniaBinaries.ps1`, after the build). The tests that write to a
domain run when `PSGPOTOOLS_TEST_LDAP_SERVER` names a domain controller and
`PSGPOTOOLS_TEST_LDAP_WRITE=1` (with a Kerberos ticket on Linux; `OADUC_TEST_LDAP_SERVER` alone for
those of the directory, which write as soon as it is set): use a test domain, they create and delete GPOs
and objects. The [technical documentation](docs/en/technical/tests.md) describes the suites.

### Releases

A commit never publishes the module: the CI only tests it. A version is published in the
[releases of the repository](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases)
when its tag is pushed, and from there in the
[APT repository](docs/en/technical/tests.md) beside the documentation. It is not published on the
PowerShell Gallery for now.

1. In `HMAD/HMAD.psd1`, `ModuleVersion` (and `Prerelease`, `preview1` for instance, while the version is
   one: a label and one digit at most, `rc1` after `preview9`); in `CHANGELOG.md`, the changes under `## <ModuleVersion> - <Prerelease>` (`## 1.0.0 - preview1`);
   in the pages Installation and Offline installation, the names of its files (a test asks for them).
2. Check it: `./CI/03_Build.ps1; ./CI/04_Publish.ps1 -Tag v1.0.0-preview1` (without `-ApiKey`, nothing is sent).
3. Merge it into `master`: the documentation and the APT repository are made from that branch, and the Release
   workflow refuses a tag that is not on it.
4. Tag the commit of `master` and push the tag: `git tag v1.0.0-preview1; git push origin v1.0.0-preview1`.

The Release workflow (`.github/workflows/release.yml`) runs every test of the CI on the tagged
commit, then `CI/04_Publish.ps1`: the tag must be the version of the manifest, and the version must have
its section in the changelog. `CI/05_Package.ps1` makes the archives from the module the tests ran, without
the Avalonia runtime (downloaded at the first window) and with the one of each platform, and
`SHA256SUMS`, attested by GitHub; then the release is created with the notes of the changelog, a prerelease
when the version is one. `CI/06_Debian.ps1` makes the Debian packages, and the Documentation workflow is
started, which makes the APT repository again.

An administrator of the repository gives the keys, before the tag:

- `./CI/Set-GalleryApiKey.ps1`, the day HMAD goes on the PowerShell Gallery: its API key, in the secret `PSGALLERY_API_KEY` of
  the environment `release`, which it reserves for the tags `v*` first (`-Reviewer <login>`: who approves
  each release). Without the key, nothing is published on the Gallery. A key expires after a year at most:
  run it again with the new one, then the job `gallery` of the release again if it failed.
- `./CI/New-AptSigningKey.ps1`, once: the key of the APT repository, in the environment `apt` reserved for
  the branch `master`. Commit the public key it writes, with its fingerprint in the two pages Installation.
- The certificate that signs the module, when there is one, in the secrets `CODE_SIGNING_PFX` and
  `CODE_SIGNING_PASSWORD` of the environment `release`.

### Pull requests

- One goal per pull request, with what it changes and why.
- Tests: a bug fix comes with the test that failed before it; a feature with tests of what it
  does and of what it refuses.
- The documentation follows the change, in English and in French: `docs/` (the module, the window, the
  Group Policy), `OADUC/docs/` (the directory), and `CHANGELOG.md`.
- A public command has a comment-based help (synopsis, each parameter, an example) whose first `.LINK` is
  its page of the documentation; after a change of a help, `./CI/03_Build.ps1; ./CI/Update-CommandReference.ps1`
  (`./OADUC/CI/Update-CommandReference.ps1` for `*-OADUC*`) writes the pages of the commands again (a test
  checks they are those of the help).
- After a change of a form (a field, a tab, a label in `Code/HMAD/Private/HMADFormCatalog.ps1`, or its text in French),
  `./CI/03_Build.ps1; ./CI/Update-DefaultForm.ps1` writes `HMAD/Resources/Forms.default.json` again, the `Forms.json` of
  every form as it is (a test checks that it is theirs, and that it changes nothing in any window).

- The repository keeps no file of Microsoft: never commit ADMX files (`sources/` is ignored).
  For a new package of Microsoft (Administrative Templates (.admx) for Windows 11), download it,
  then `./CI/03_Build.ps1; ./CI/Update-AdmxCatalog.ps1 -MsiPath <package> -Uri <its address> -Name <its name> -Page <its page>`
  pins it for `Install-PSGPOAdmx`, and `./CI/Get-AdmxSource.ps1` installs its files for the tests.
- Write like the code around: its names, its comments (why, not what), its error messages (what
  happened and what to do).
- The CI must pass on Windows, Linux and against Samba.
- What you contribute is under the [Apache License 2.0](LICENSE); the [NOTICE](NOTICE) keeps its credits.

# Tests

The tests are [Pester](https://pester.dev) tests (5 or later; the CI runs them with 6.2), run against the
built module, in two suites: `CI/tests` for the Group Policy and what HMAD adds (the window of
`Start-HMAD`, the central store, the package of a release), `OADUC/CI/tests` for the directory
([its tests](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/technical/tests/)).

```powershell
pwsh -File CI/03_Build.ps1
pwsh -File CI/Get-AdmxSource.ps1      # once: the ADMX files of Windows the tests read
$Config = New-PesterConfiguration
$Config.Run.Path = 'CI/tests'           # or 'OADUC/CI/tests'
$Config.Output.Verbosity = 'Detailed'
Invoke-Pester -Configuration $Config
```

| File | Covers |
|---|---|
| `PSGPOTools.Model.tests.ps1`, `GPOToolsUtility.tests.ps1` | ADMX, ADML, categories, policies |
| `PSGPOTools.RegistryPol.tests.ps1`, `PSGPOTools.Setting.tests.ps1` | Registry.pol, the state of every policy of the ADMX set, settings reports |
| `PSGPOTools.AccessControl.tests.ps1` | security descriptors, security filtering, SYSVOL ACL |
| `PSGPOTools.Backup.tests.ps1` | backups, comparison, restore, notes, drift, recycle bin, templates |
| `PSGPOTools.Configuration.tests.ps1` | the configuration of the domain |
| `PSGPOTools.Hardening.tests.ps1` | what a hostile file, attribute, tool or domain could do ([hardening](hardening.md)) |
| `PSGPOTools.Workflow.tests.ps1` | the approval workflow |
| `PSGPOTools.Delegation.tests.ps1` | the rights read from the directory |
| `PSGPOTools.Ldap.tests.ps1` | LDAP, gPLink, samba-tool, RSAT (mocked), and against a domain controller |
| `PSGPOTools.PasswordPolicy.tests.ps1` | the fine-grained password policies: the values of the directory, the checks, the PSO that applies and why, the commands |
| `PSGPOTools.Gui.tests.ps1` | the real windows of the consoles of the Group Policy (`-OnShown`), an error no handler caught |
| `PSGPOTools.WindowCode.tests.ps1` | the code of the GPO console read as a syntax tree: each variable it reads is assigned or a control of its XAML |
| `PSGPOTools.Health.tests.ps1` | the health of the GPOs and their replication between domain controllers (three simulated) |
| `PSGPOTools.Posture.tests.ps1` | the security posture: the rights too wide in the directory and in SYSVOL, the Tier 0 and its groups, the findings to the log of the system |
| `PSGPOTools.Inheritance.tests.ps1` | the links of a domain or an OU by link order, and the GPOs that apply there by precedence (`Get-PSGPOInheritance`) |
| `PSGPOTools.AvaloniaInstall.tests.ps1` | the Avalonia runtime: its pinned packages and files, where they come from, the checks before it is loaded |
| `PSGPOTools.WellKnownSid.tests.ps1` | the well-known accounts: their table, the names typed in English or French, the suggestions while typing and the completion of the commands |
| `HMAD.Module.tests.ps1` | one module: its public functions, no function nor class defined twice, its license and its credits, the section of `CHANGELOG.md` for its version |
| `HMAD.Gui.tests.ps1` | the real window of `Start-HMAD`: each tool in it with its own variables, left as it was, a tool that cannot open, the theme and the language of every tool, About |
| `HMAD.CentralStore.tests.ps1` | the central store: when the console proposes it, its window, a product that fails, the menu of the domain |
| `HMAD.Configuration.tests.ps1`, `HMAD.MoveConfiguration.tests.ps1` | the configurations of the domain in the folder HMAD of SYSVOL: read there, else in the former folders, a file that cannot be read, `Move-HMADConfiguration` |
| `HMAD.ConfigurationState.tests.ps1` | two domains in one session: each directory keeps its own configuration, freed with it, in the workers too |
| `HMAD.Locator.tests.ps1` | the domain controllers of a domain from its DNS name, against DNS and TCP servers the tests make on this computer: a truncated answer, a wrong one, a loop in the names, no answer, the priorities, the PDC emulator first |
| `HMAD.Connection.tests.ps1` | `-DomainName` of the consoles and the commands: the domain read is the one asked for, with the same account |
| `HMAD.ConnectionBar.tests.ps1` | the bar of the connection in every console: another domain, another domain controller, from the sample directory and after a reading that failed, what it refuses, its worker, the memory; in the window of `Start-HMAD`, two tools on two domains |
| `HMAD.FormTarget.tests.ps1` | the domain controller `Import-HMADForm`, `Remove-HMADForm` and `Export-HMADForm` work on: the PDC emulator, or the one of `-Server`, nothing written when it does not answer |
| `HMAD.UserFolder.tests.ps1`, `HMAD.FolderTakeOver.tests.ps1` | the folders of the user: no test in those of the person who runs them, the former folders taken over (both there, no right to write, several consoles at once, the variables) |
| `HMAD.LdapReferral.tests.ps1` | a domain controller that refers a change to another one: an error and nothing in the audit log, for each kind of change; no request that writes sent without `Send-HMADLdapChange` |
| `HMAD.Ldap.tests.ps1` | the commands named after the modules GroupPolicy and ActiveDirectory, called as the scripts written for these modules call them, and the files of the folder `HMAD` of SYSVOL, against a domain controller only |
| `HMAD.TwoControllers.tests.ps1` | which domain controller HMAD works on, and which one gets the forms and the configuration, between two domain controllers only (`CI/Start-SambaReplicationLab.sh`) |
| `HMAD.Release.tests.ps1` | the build reproducible, the package of a release (SHA256SUMS, signature, catalog), the rules of the workflows |
| `PSGPOTools.Public.tests.ps1` | the commands exported |
| `PSGPOTools.Update.tests.ps1` | the versions of HMAD and `Test-PSGPOUpdate` (the releases of GitHub mocked) |

## Against a domain controller

The integration tests run when a domain controller is given, with a Kerberos ticket of an
administrator of the domain:

```bash
kinit administrator@HARDENBOX.LABO
export PSGPOTOOLS_TEST_LDAP_SERVER=dc.hardenbox.labo   # reads the domain
export PSGPOTOOLS_TEST_LDAP_WRITE=1                    # also creates, links, writes and deletes
pwsh -c 'Invoke-Pester CI/tests'
```

With `PSGPOTOOLS_TEST_LDAP_WRITE=1`, they create an OU and GPOs named `PSGPOTools test ...`, link
them, write their settings, delete and restore one, and delete everything they created at the end,
whatever failed. For the password policies (Linux, `samba-tool`), they create a user, a global and
a domain local security group, and PSOs named `PSO test ...`: protected from accidental deletion,
renamed, applied directly and through the groups, a change made meanwhile refused, the PSO the
console finds compared with `msDS-ResultantPSO`; then they delete them. The commands named after
GroupPolicy and ActiveDirectory (`HMAD.Ldap.tests.ps1`) write in units and GPOs named `HMAD Tests ...`,
deleted at the end: at the root of the domain, or below the unit whose distinguished name is in
`HMAD_TEST_OU`. They also write and delete the files of the folder `HMAD` of SYSVOL, only in a domain
that has none of them; a configuration without any setting, as HMAD makes it, is put aside, then put back.
And only on the PDC emulator, where these commands write without `-Server`.

With `PSGPOTOOLS_TEST_LAB_SCRIPTS=1` too (Linux), they run the Linux scripts of the
[lab](../getting-started/lab.md), `New-PSGPOTierLab.ps1` and `Grant-PSGPOTierDelegation.ps1`, twice
each: the OUs, groups and accounts of the tiers, the password of the lab (a Kerberos ticket of
`tiers1`), the delegation of the links and of the creation of GPOs (the workflow enabled for the test). They change the domain for
good: the job `test-samba` of the CI sets it, on its throwaway domain only.

The writes of an approval (`PSGPOTools.Hardening.tests.ps1`) are tested with mocks: their order
(SYSVOL, the objects the GPO holds, then the GPO), the GPO left pending when SYSVOL fails, the
permissions removed and reported. The whole workflow, with its two accounts, runs against the domain
controller too (*Approval written to a domain controller*), after the scripts of the lab:

- `tiers1`, in a process of its own with its Kerberos ticket, creates a GPO: it waits, nobody
  applies it; `tiers1` adds a permission of its own (Domain Users, full control);
- the administrator approves it: Domain Admins owns the GPO and its SYSVOL folder, the permission
  `tiers1` added and its own rights are gone (and reported), Authenticated Users applies it;
- `tiers1` cannot write it anymore;
- a GPO `tiers1` changes after its review is not approved, and stays pending.

The configuration of the domain is kept and written back byte for byte. On a lab of your own,
`PSGPOTOOLS_TEST_TIER1_CCACHE` gives the ticket of a creator (`FILE:/tmp/krb5cc_tiers1`) instead of
the password of the lab.

### What a job must run

`CI/Invoke-Tests.ps1 -RequireRun` names the blocks (`Describe`, `Context`, wildcards) a run is
there for: a test of them skipped with its block (a runtime of Avalonia missing, a variable of the
domain misnamed) or not run, or no test of them at all, fails the run. A test that skips itself for
another platform (`-Skip:$IsWindows`) does not. Each run writes a table of its files (passed,
failed, skipped, not run) to the summary of its job on GitHub (`GITHUB_STEP_SUMMARY`).

## CI

`.github/workflows/ci.yml` runs eight jobs on each push to `master` and `main`, and on each pull request
(with the rights to read the repository only; the actions pinned to a commit, Pester, PSScriptAnalyzer
and the site generator to a version):

| Job | Runs |
|---|---|
| `build` | builds the module once (`CI/03_Build.ps1`), checks its manifest is the one of the repository, and gives it to the other jobs (the artifact `module`): they test this one, and the release publishes it |
| `test` | builds the module again on Windows and checks it is the same bytes (the build is reproducible), PSScriptAnalyzer on `Code/` and `OADUC/Code/` (`PSScriptAnalyzerSettings.psd1`: no error, no warning), then every test on `windows-latest`, a run for each suite; the windows must run (`-RequireRun`) |
| `test-linux` | every test on `ubuntu-latest` (Avalonia on Xvfb), a run for each suite; the windows must run |
| `test-samba` | the tests that write to a domain, against a Samba AD DC provisioned on the runner (`CI.TEST`, Ubuntu 24.04 and 26.04), with a Kerberos ticket of its administrator; the reading of the domain, the scripts of the lab, the approval, the changes, the password policies, the tests of the directory and the commands named after GroupPolicy and ActiveDirectory, with the files of the folder `HMAD` of SYSVOL, must run |
| `test-replication` | `OADUC.Replication.tests.ps1` and `HMAD.TwoControllers.tests.ps1` between two Samba AD domain controllers on the runner (Ubuntu 26.04), each in network and mount namespaces of its own |
| `test-windows-dns` | `OADUC.DnsServer.tests.ps1` on the DNS server of Windows installed on the runner, which is not a domain controller: a zone moved between the partitions, or put in Active Directory, is not tested there |
| `test-dhcp` | the tests of the DHCP servers of the directory, against Kea and ISC dhcpd installed on the runner (Ubuntu 24.04); both must run |
| `test-debian` | the Debian packages (`CI/06_Debian.ps1`) and their APT repository, signed with a key of the job (`CI/07_AptRepository.ps1`); then, in a new container of Debian 12 and 13 and of Ubuntu 24.04 and 26.04, `CI/Test-DebianPackage.sh`: `apt` refuses an index that was changed, installs HMAD, the command `hmad` opens the window, a purge leaves nothing |

The page of each public command (`docs/<language>/reference/commands/`, and its entry in the menu) is
written from its help by `CI/Update-CommandReference.ps1`, after `CI/03_Build.ps1`; the first `.LINK` of
the help of a command is its page, which `Get-Help <command> -Online` opens. A test checks that the pages
are those of the help. The commands of the directory have theirs in `OADUC/docs`
(`OADUC/CI/Update-CommandReference.ps1`).

The repository keeps no file of Microsoft. The tests read the ADMX files of Windows from
`sources/PolicyDefinitions`, which is not in Git: `CI/Get-AdmxSource.ps1` installs them there with
`Install-PSGPOAdmx -AllLanguages`, from the package of Microsoft the module pins, kept in
`sources/package` (the CI caches it). `Install-PSGPOAdmx` installs only the package that
`HMAD/Resources/PolicyDefinitions.json` pins (its address, size and SHA-256), and from it only the
files pinned (each set, the `.admx` files and each language: its number of files and a SHA-256, the
case of the names aside). For a new package of Microsoft, `CI/Update-AdmxCatalog.ps1 -MsiPath`
writes the catalog again; a test checks it.

`.github/workflows/release.yml` makes the release of GitHub for a tag of a version
(`v1.0.0-preview1`) only, never for a commit. It runs the jobs of the CI on the tagged commit, then these
steps, each job with the rights it needs and those only:

1. `CI/04_Publish.ps1` checks the version (the tag is the version of the manifest, `CHANGELOG.md` has its
   section: the notes of the release);
2. `CI/05_Package.ps1` makes the package from the module the tests ran (the artifact `module`, never a
   build of its own): signed with Authenticode, with its catalog `HMAD.cat`, when the secrets
   `CODE_SIGNING_PFX` (the PFX in Base64) and `CODE_SIGNING_PASSWORD` are given; its archive, the
   [offline archives](../getting-started/offline.md) with the Avalonia runtime of each platform, and
   `SHA256SUMS`;
3. on Linux, `CI/06_Debian.ps1` makes the Debian packages from the archives of `linux-x64` and
   `linux-arm64`, and adds them to `SHA256SUMS`;
4. `actions/attest` attests every file of `SHA256SUMS` (`gh attestation verify`);
5. `CI/04_Publish.ps1` checks the package, and the release of GitHub is created with the notes of the
   version, the archives, the packages and `SHA256SUMS`: a prerelease when the version is one;
6. `CI/04_Publish.ps1 -ApiKey` would publish the same package on the PowerShell Gallery, with the secret
   `PSGALLERY_API_KEY`: there is none for now, and nothing is published there;
7. the Documentation workflow is started: the site, and the APT repository with the new packages.

The secrets are those of the environment `release`, which `CI/Set-GalleryApiKey.ps1` reserves for the tags
`v*`: without this rule, the workflow of any branch could read them.

The **APT repository** (`<site>/apt`) is made again at each publication of the site, by the job `apt` of
`.github/workflows/docs.yml`, from the releases of GitHub: the last five versions and the last five
previews. A package is taken only with the attestation of the Release workflow for the tag of its release.
`CI/07_AptRepository.ps1` makes the suites `stable` (without the previews) and `preview`, and signs them.
The private key is the secret `APT_SIGNING_KEY` of the environment `apt`, which serves the branch `master`
only; the public one is `CI/debian/hardensamba-hmad.asc`, and no other key can sign.
`CI/New-AptSigningKey.ps1` makes both, once. Without the public key in the repository, there is no APT
repository; with it, a site that cannot be signed is not published.

The documentation is built and published on GitHub Pages by `.github/workflows/docs.yml`, started by hand
or by a release: this one at the root of the site (`en/`, `fr/`), the one of the directory (`OADUC/docs`) beside it
(`directory/en/`, `directory/fr/`). A page or a configuration broken fails it. It makes the Changelog
page from `CHANGELOG.md`, and puts the version of the module (`ModuleVersion` and
`Prerelease` of its manifest) and the commit the site is built from in the footer of every page. It fetches the whole
history of git: each page says its authors (`git-authors`, Zensical 0.1.5) and the dates of its last
change and of its creation (`git-revision-date-localized`).

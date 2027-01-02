<p align="center"><img src="docs/assets/logo/hgpm.png" alt="HMAD" width="128"></p>

# Harden Box for Samba AD - Management Tools (HMAD)

[![CI](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/actions/workflows/ci.yml/badge.svg)](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/actions/workflows/ci.yml)

English | [Français](README.fr.md)

**HMAD** manages a **Samba AD** or **Windows Active Directory** domain from **Windows or Linux**: its
Group Policy, its users, groups and computers, its passwords, its delegation, its DNS, DHCP and
sites. It is one PowerShell 7 module with one console, written with [Avalonia](https://avaloniaui.net/).

![The window of HMAD, on the Group Policy](docs/assets/screenshots/hmad-window.png)

## What it does

**One module.** `Import-Module HMAD` gives every command:

- `*-PSGPO*`: the Group Policy;
- `*-OADUC*`: the directory;
- commands with the names of those of the modules **GroupPolicy** and **ActiveDirectory** of Microsoft
  (`Get-GPO`, `New-GPO`, `Set-GPRegistryValue`, `Get-ADUser`, `New-ADUser`...), written for HMAD, for the
  scripts you have. What each one takes and leaves: [GroupPolicy](docs/en/compatibility-grouppolicy.md),
  [ActiveDirectory](docs/en/compatibility-activedirectory.md).

They work through LDAP and SMB, never through ADWS, so they work the same on Samba. Beside RSAT or the
module SambaAD, give the module to choose (`HMAD\Get-GPO`, `GroupPolicy\Get-GPO`, `SambaAD\Get-ADUser`):
[which one comes first](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/installation/#beside-rsat).

**One console.** `Start-HMAD` opens a window with a tool for each part of the domain:

| Tool | What for |
|---|---|
| Group Policy | the GPOs, their links and settings (ADMX, security, preferences), their backups and history, an approval workflow, the WMI filters, Policy Analyzer |
| Users and computers | the accounts, groups, computers and OUs, as Active Directory Users and Computers |
| Passwords | the fine-grained password policies (PSO), and the one an account gets |
| Delegation | who may do what on the OUs and the objects |
| DNS, DHCP, Sites and services | the zones and records, the DHCP servers, the sites of the forest |
| AD Editor | every attribute of every object, as ADSI Edit |
| Audit log | each change made with HMAD, by whom, from where |
| Configuration | the settings of the domain, the same for every console |

What an account sees and changes is what the domain lets it: HMAD adds no service and no right of its
own.

## Quick start

PowerShell **7.4 or later**, on Windows or Linux.

- **Debian and Ubuntu**: `sudo apt install hmad`, once [the APT repository of HMAD](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/installation/#the-module)
  is added.
- **Windows**, and the other distributions of Linux: extract the archive of a
  [release](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases) in
  [a folder of modules](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/installation/#the-module).

Without internet, the archives of each platform and the Debian packages have the Avalonia runtime; PowerShell and the
libraries of the system are still needed ([offline installation](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/offline/)).
HMAD is not on the PowerShell Gallery yet.

Or build it from the repository:

```powershell
git clone https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools.git
cd Harden-Box-For-Samba-AD-Management-Tools
pwsh -File CI/03_Build.ps1          # builds HMAD/HMAD.psm1
Import-Module ./HMAD/HMAD.psd1
```

Then:

```powershell
Import-Module HMAD                  # not after a build: it is imported already
Start-HMAD                          # the domain of the computer, or -Server dc.example.com
Get-Command -Module HMAD            # the commands
```

The first time a window opens, HMAD downloads its Avalonia runtime from nuget.org, each package checked
against its pinned SHA-512; the Debian package has it already, and so do the archives
`HMAD-<version>-win-x64.zip`, `-linux-x64`..., for a computer without internet. What each
platform needs (RSAT on Windows; Kerberos, `samba-tool`, `smbclient` and the SASL GSSAPI module on Linux)
is in [Installation](docs/en/getting-started/installation.md).

When the domain has no central store of the administrative templates (ADMX), the console proposes to
create it, with the files of Windows and of the products you choose, from their publishers.

**Coming from HGPM or OADUC, or from HMAD 1.0.0-preview4?** HMAD reads the same configurations, backups
and logs. Uninstall the two modules, which have commands of the same names, and once every console is
updated, move the configuration of the domain to its new folder:
[what changes](docs/en/getting-started/installation.md#coming-from-hgpm-or-oaduc).

## Documentation

- [The module, the window and the Group Policy](docs/en/index.md) ([français](docs/fr/index.md))
- [The directory](OADUC/docs/en/index.md) ([français](OADUC/docs/fr/index.md))
- [The changes of each version](CHANGELOG.md)

## Development

The sources are in `Code/` (the Group Policy, and `Code/HMAD/` for what HMAD adds) and `OADUC/Code/` (the
directory); `CI/03_Build.ps1` concatenates them into `HMAD/HMAD.psm1`, which is not versioned. The tests
need Pester 5.5+:

```powershell
pwsh -File CI/03_Build.ps1
pwsh -File CI/Get-AdmxSource.ps1                       # once: the ADMX files of Windows the tests read
pwsh -File CI/Invoke-Tests.ps1                         # every test
pwsh -File CI/Invoke-Tests.ps1 -Path OADUC/CI/tests    # those of the directory only
```

The CI runs them on Windows and Linux (the windows included, on Xvfb on Linux), and the tests that
write to a domain against a Samba AD DC. See the [architecture](docs/en/technical/architecture.md),
[contributing.md](contributing.md) to contribute, and [SECURITY.md](SECURITY.md) to report a
vulnerability.

## License and credits

[Apache License 2.0](LICENSE), with its [NOTICE](NOTICE): a redistribution of HMAD, or a work derived
from it (a fork included), keeps the NOTICE and its credits, and says what it changed.

HMAD is a fork of two projects of **JM2K69**, under the Apache License 2.0:

- [HGPM](https://github.com/JM2K69/PSGPOTools) (PSGPOTools), the Group Policy: started by **NicolasBn** as a
  reader of ADMX and ADML files (MIT License, its notice kept in [NOTICE](NOTICE)), then developed by
  JM2K69. Its versions up to 0.1.15-alpha were released under the MIT License.
- [OADUC](https://github.com/JM2K69/OADUC), the directory, imported with its history.

GroupPolicy and ActiveDirectory are modules of Microsoft: HMAD has commands of the same names, and nothing
of these modules.

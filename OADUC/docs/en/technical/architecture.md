# Architecture

HMAD merges two modules: HGPM (the Group Policy, `*-PSGPO*`) and OADUC (the directory, `*-OADUC*`).
The sources of each stay at their paths, so that what their projects publish can still be merged.
This page is about the directory; the
[page of the main site](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/technical/architecture/)
has the Group Policy and the window of `Start-HMAD`.

## The repository

```text
OADUC/                  the directory (from OADUC)
  Code/
    Classes/            PowerShell classes: the model (the directory of a domain and its containers),
                        the platform, security descriptors, well-known SIDs, the rows of the windows
    Functions/Private/  the implementation: LDAP, SYSVOL, configuration, logs, audit log, add-ons,
                        updates, languages, the Avalonia runtime and the windows...
    Functions/Public/   the commands *-OADUC*
  CI/tests/             its Pester tests (and their fixtures)
  docs/                 this documentation (en, fr, assets)
Code/                   the Group Policy (from HGPM), in the same folders
  HMAD/                 what HMAD adds: Start-HMAD and its window, which hosts the consoles of both
CI/
  03_Build.ps1          builds the module from Code/, OADUC/Code/ and Code/HMAD/
  03_postContent.ps1    the end of the module: what its import says
  Invoke-Tests.ps1      builds the module and runs the tests of both parts
  tests/                the tests of the Group Policy, and those of HMAD (HMAD.*.tests.ps1)
HMAD/
  HMAD.psd1             the manifest (FunctionsToExport written by the build)
  HMAD.psm1             built: the classes, then the private and public functions (never edited)
  Avalonia/             Get-AvaloniaBinaries.ps1, and bin/ (the runtime, not committed)
  Resources/, Samples/  those of the Group Policy
  OADUC/Resources/      Configuration.psd1, AvaloniaPackages.json, Strings/ (fr-FR.psd1), Icons/, oaduc.png
  OADUC/Samples/        Directory.sample.json (a directory in memory)
```

On the pages of this documentation, `Resources/` and `Samples/` are those of `HMAD/OADUC/`.

`CI/03_Build.ps1` concatenates the classes of the three sources, their private functions, their
public functions, then `CI/03_postContent.ps1` into `HMAD.psm1`, and writes the public functions in
the manifest. It stops when two sources define the same function or the same class. The build is
reproducible: no date, the files in the order of their names (ordinal), LF line endings, UTF-8
without BOM, so that the same sources give the same bytes on any computer
([offline installation](../getting-started/offline.md)). The module name is always `HMAD`, whatever
the folder of the repository is called.

## Layers

```mermaid
flowchart TB
    subgraph UI[Windows - Avalonia]
        host[Start-HMAD<br/>one window, a page per console]
        window[Show-OADUCUsersAndComputers<br/>and the other consoles<br/>XAML parsed at runtime]
    end
    subgraph Commands[Public commands]
        cmds[Get-OADUCDirectory, Get-OADUCConfiguration,<br/>Get-OADUCAuditLog, Save-OADUCAddOnConfiguration<br/>and the other OADUC commands]
    end
    subgraph Model[Model - classes]
        dir[OADUCDirectory<br/>in memory]
        ldapdir[OADUCLdapDirectory<br/>a domain]
    end
    subgraph Domain[The domain]
        ldap[LDAP<br/>System.DirectoryServices.Protocols]
        sysvol[SYSVOL<br/>UNC / smbclient]
    end
    audit[Audit log<br/>a folder, or a share:<br/>UNC / smbclient / Python bindings]
    host --> window
    window --> dir
    cmds --> dir
    ldapdir -. inherits .-> dir
    ldapdir --> ldap
    ldapdir --> sysvol
    window --> audit
    cmds --> audit
```

### Loading the module

`Import-Module HMAD` defines the classes and the functions of both parts, then runs the end of the
module (`CI/03_postContent.ps1`): `Write-PSGPOImportBanner` says the version of HMAD loaded, the
add-ons installed, and the command that updates HMAD when the releases on GitHub have a newer version
(not in a CI, nor in a non-interactive session, nor with `PSGPOTOOLS_SKIP_UPDATE_CHECK=1`). It never
fails the import.

The rest waits for its first use:

- the platform (`Get-OADUCPlatform`), detected once and kept in the module;
- the add-ons, loaded the first time something needs them ([add-ons](add-ons.md));
- Avalonia, loaded by the first window: the module loads before it, so its functions take the
  Avalonia objects untyped;
- the configuration of the domain, read with the directory (`Get-OADUCDirectory`).

### The model

`OADUCDirectory` is a domain in memory: the domain and its containers (`OADUCContainer`, of the
kind `Domain`, `OrganizationalUnit`, `Container` or `Builtin`), as Active Directory Users and
Computers shows them. Its methods find and list the containers (`FindContainer`, `GetContainers`),
add them (`AddContainer`, `AddOrganizationalUnit`), sort them by name (`SortContainers`), and read
and write the configuration of the domain (`ReadConfigurationFile`, `WriteConfigurationFile`). The
objects of a container are read when they are asked for (`GetObjects`, `FindObjects`,
`ReadAttributes`), and changed as Active Directory Users and Computers changes them: `NewObject`,
`NewOrganizationalUnit`, `SetAccountEnabled`, `UnlockAccount`, `ResetPassword`, `RenameObject`,
`MoveObject`, `RemoveObject`, `SetDeletionProtection`, `AddGroupMember`, `RemoveGroupMember`.

A change goes through a hidden `AssertWritable` first: refused when the directory is read only
(`IsReadOnly`), then asked to the add-ons (`BeforeChange`). A hidden `Load*` / `Save*` method
then does the work.

- In memory (`Import-OADUCDirectory`, the sample `Samples/Directory.sample.json`, the tests), these
  methods keep the configuration in memory, and no add-on is asked: the directory is not the
  domain.
- `OADUCLdapDirectory` (`Get-OADUCDirectory`) overrides them: the configuration is a file of the
  SYSVOL of the domain controller the directory was read from ([SYSVOL](sysvol.md)), an add-on may
  refuse a change (`Invoke-OADUCAddOnBeforeChange`), and the change goes to the audit log.

So the commands are the same code for a domain and for the tests, and a change refused leaves the
domain as it was. In memory, a change does what a domain controller would: a SID after the last
one, no name twice in a container, the groups of an object moved or deleted following it.

`OADUCLdapDirectory` also keeps where it comes from: the domain controller (`Server`), its
directory service (`ServerType`: `Samba AD` or `Active Directory`), the version of Samba
(`ServerVersion`), the PDC emulator (`PdcEmulator`), the account (`Account`, `AccountSid`), whether
it administers the domain (`IsDomainAdministrator`) and its tier in the audit log (`AuditTier`)
([LDAP](ldap.md)).

### The platform

`Get-OADUCPlatform` detects once what the computer is (`OADUCPlatform`): Windows, Linux or macOS,
member of a domain or domain controller (CIM `Win32_ComputerSystem` on Windows; Samba `smb.conf`,
`krb5.conf` elsewhere), its domain and realm, its addresses, `samba-tool`, the LDAP library. Each
operation then takes the way of its platform:

| Operation | Windows | Linux |
|---|---|---|
| Read the directory | LDAP, the identity of the session (Negotiate) | LDAP, Kerberos (SASL GSSAPI) |
| Read and write SYSVOL (the configuration of the domain) | UNC path | `smbclient` with Kerberos |
| Read the audit log on a share | UNC path | `smbclient` with Kerberos |
| Add a line to the audit log on a share | UNC path, append only | Samba Python bindings (`libsmb`) |
| Permissions of the share of the audit log | .NET access control | Samba Python bindings (`libsmb`) |
| Log of the system | Windows event log | syslog / journald (`logger`) |

### The windows

The windows are [Avalonia 11](https://avaloniaui.net/), hosted by PowerShell 7
([user interface](user-interface.md)):

- **The runtime**: `Initialize-OADUCAvaloniaRuntime` loads it once per process, for the runtime of
  the computer (`win-x64`, `win-arm64`, `linux-x64`, `linux-arm64`, `osx`). It is in
  `Avalonia/bin/<rid>` of the module, else in the data folder of the user; the first window
  installs it from nuget.org (or `OADUC_NUGET_SOURCE`), each package checked against the SHA-512
  pinned in `Resources/AvaloniaPackages.json`. Each file of the runtime is checked against its
  pinned SHA-256 each time it is loaded, with no other library in its folder.
  `OADUC_AVALONIA_NO_DOWNLOAD=1` forbids the download. `Start-HMAD` loads the same runtime with the
  function of the Group Policy, which reads the variables `PSGPOTOOLS_*`
  ([installation](../getting-started/installation.md#the-avalonia-runtime)).
- **The XAML** of each window is a string (`Get-OADUCUsersWindowXaml`,
  `Get-OADUCAuditLogWindowXaml`...), translated, then parsed at runtime
  (`AvaloniaRuntimeXamlLoader.Parse`): no compiled assembly of the module.
- **The loop**: each window runs its own dispatcher loop (`Invoke-OADUCWindowLoop`,
  `Dispatcher.UIThread.MainLoop`) until it is closed: the call blocks. A console in the window of
  `Start-HMAD` runs in the loop of that window.

### The window of Start-HMAD

`Start-HMAD` shows the consoles of the directory and those of the Group Policy in one window and one
process, each with the code it has in a window of its own:

- A tool opens the first time it is chosen, with the command that opens it alone (`Show-OADUC*`). It
  then stays as it was left when another one is shown.
- Each console runs in a dynamic module of its own: the handlers of one never find the variables of
  another.
- A console that does not open says why in its page, with **Retry**, and the technical log has it; the
  others go on.

[The user interface](user-interface.md#the-consoles-in-the-window-of-start-hmad) says how a console
is written to run in both.

## Principles

- **No password is ever handed to a tool**: Kerberos for `smbclient` and the Samba Python bindings
  (never a prompt: no standard input, `--use-kerberos=required`), never a password over plain LDAP
  outside Windows.
- **A command of the system never waits for the user**: its standard input is closed at once, it
  is stopped after a time limit, and the technical log has it (`Invoke-OADUCNativeCommand`).
- **The rights are those of the domain**: the console reads what the account may create and
  whether it administers the domain, and lets the domain refuse the rest; only the administrators
  of the domain write its configuration (SYSVOL).
- **A change goes through one gate**: refused for a directory read only, or by an add-on, before
  anything is written; once made, it goes to the audit log.
- **No file is half written**: a file of SYSVOL is written aside, then renamed over the former one.
- **Read as data**: the configuration files are read with `Import-PowerShellDataFile`, never run.
- **What the console does not know is kept**: a setting written by a newer console is left out with
  a warning, and kept when the configuration is saved again; the ACEs it does not edit are kept
  byte for byte.

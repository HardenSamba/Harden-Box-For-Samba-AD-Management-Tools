# Installation

The consoles and the commands of the directory are part of the module HMAD: installing HMAD installs
them. HMAD needs **PowerShell 7.4 or later** on every platform; what else the directory needs depends
on the platform, and is on this page.

## The module

HMAD is installed from the PowerShell Gallery, or with `apt` on Debian and Ubuntu, once its repository is
added; or from the [releases of its repository](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases):

```powershell
Install-PSResource -Name HMAD -Prerelease                    # Windows and Linux
Install-Module -Name HMAD -AllowPrerelease -AllowClobber     # the same, with PowerShellGet
```

```bash
sudo apt install hmad                                        # Debian and Ubuntu
```

The page [Installation](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/installation/) of the main site has the details (the
APT repository, the archives), and what the Group Policy needs (the ADMX files, `samba-tool`...). For a computer without internet, see
the [offline installation](offline.md).

!!! warning "Uninstall HGPM and OADUC"
    HMAD has the commands of the modules HGPM and OADUC, under the same names. With one of them still
    installed, PowerShell loads a command from the module it finds first. Uninstall them:

    ```powershell
    Uninstall-PSResource -Name OADUC, HGPM -Version *
    ```

    The configuration of the domain, the audit log and the settings of the user are kept: HMAD reads
    them where they are.

## RSAT is not needed

The directory is read and changed over **LDAP**, and SYSVOL and the shares over **SMB**, from Windows
and Linux: neither the module ActiveDirectory of Microsoft nor its web service (ADWS) on the domain
controllers, nor any tool of RSAT, is used. When a module that has the same command names is loaded
too (SambaAD, ActiveDirectory), the commands of HMAD come first; the others stay reachable by their
qualified name (`SambaAD\Get-ADUser`).

## The Avalonia runtime { #the-avalonia-runtime }

The windows run on Avalonia 11. Its assemblies are not shipped with the module: the first time a
window opens, HMAD downloads the 21 NuGet packages of `Resources/AvaloniaPackages.json` for the
runtime of the computer (`win-x64`, `win-arm64`, `linux-x64`, `linux-arm64`, `osx`), checks each
one against its pinned SHA-512 (the hash of the nuget.org catalog) before extracting anything,
then each file of the runtime against its pinned SHA-256, and puts them in place at once. HMAD
checks these files again each time it loads them, and refuses a library added next to them.

They go into the module folder (`Avalonia/bin/<rid>`), shared by every window of HMAD, when it can be
written to, else into the data folder of the user. `Avalonia/Get-AvaloniaBinaries.ps1` installs them
beforehand, or for another computer. It loads the module: from the repository, build it first
(`CI/03_Build.ps1`).

```powershell
./HMAD/Avalonia/Get-AvaloniaBinaries.ps1 -Rid linux-x64
```

The window of `Start-HMAD` and a console of the directory opened alone (`Show-OADUC*`) each read
variables of their own:

| | `Start-HMAD` | `Show-OADUC*` alone |
|---|---|---|
| Forbids the download (offline computers: the [offline archives](offline.md) of each release have the runtime) | `PSGPOTOOLS_AVALONIA_NO_DOWNLOAD=1` | `OADUC_AVALONIA_NO_DOWNLOAD=1` |
| Takes the packages from an internal NuGet feed, or a folder of `.nupkg` files ([offline installation](offline.md#internal-nuget-feed)) | `PSGPOTOOLS_NUGET_SOURCE` | `OADUC_NUGET_SOURCE` |
| The data folder of the user, when the module folder cannot be written to | `PSGPOTools/Avalonia` | `OADUC/Avalonia` |

The data folder is in `%LOCALAPPDATA%` on Windows, `~/.local/share` on Linux. The pinned hashes apply
whatever the source. A download is tried three times, two minutes each.

The commands that do not open a window (`Get-OADUCDirectory`, `Get-OADUCAuditLog`,
`Invoke-OADUCAuditRetention`...) never need Avalonia.

## Windows

| Need | Why | How |
|---|---|---|
| A domain account | HMAD reads the domain with the identity of the session (Kerberos) | log on with it, or give `-Credential` |

Nothing else: LDAP goes through the library of Windows (a signed and sealed session), SYSVOL and
the share of the audit log through their UNC path (`\\dc\SYSVOL\domain\OADUC`), with the identity
of the session.

!!! warning "A session opened by SSH with a key"
    An OpenSSH session opened with a key has no network credentials (S4U logon): LDAP binds
    fail and SYSVOL cannot be reached. Run HMAD in an interactive session, or over SSH with a
    password.

!!! note "-Credential on Windows"
    On Windows, a domain read with `-Credential` is read with that account in the directory
    **and in SYSVOL**: HMAD opens an SMB connection to `\\<dc>\SYSVOL` with it, as
    `net use \\<dc>\SYSVOL /user:...` does. Windows has one account per server in a session: if
    the session already reaches that server with another account, HMAD says so
    (`net use \\<dc>\* /delete` closes those connections).

## Linux

| Need | Why | Debian / Ubuntu | RHEL / Fedora |
|---|---|---|---|
| OpenLDAP client library | LDAP from .NET | `apt install libldap2` | `dnf install openldap` |
| SASL GSSAPI module | Kerberos over LDAP | `apt install libsasl2-modules-gssapi-mit` | `dnf install cyrus-sasl-gssapi` |
| Kerberos client | the ticket HMAD uses (`kinit`), and its check (`klist`) | `apt install krb5-user` | `dnf install krb5-workstation` |
| `smbclient` | read and write SYSVOL (the configuration of the domain), read the audit log on a share, archive its old months | `apt install smbclient` | `dnf install samba-client` |
| `python3`, the Samba Python bindings | write the audit log on a share (append only), read the owners of its files, prepare the share (`Initialize-OADUCAuditShare`); reach the DHCP and DNS servers of Windows; force the replication (**Replicate Now**), move a DNS zone | `apt install python3-samba` | `dnf install python3-samba` |
| A graphical session | the windows (X11, or Wayland with XWayland) | | |

HMAD authenticates with **Kerberos**: get a ticket first, and give the domain controller by its
DNS name (Kerberos needs the name, not the IP address).

```bash
kinit administrator@HARDENBOX.LABO
klist
```

HMAD checks the ticket (`klist -s`) before it reaches SYSVOL or changes the domain: an expired
ticket stops it before anything is written. A password is never given to `smbclient`, and never sent
over plain LDAP: with `-Credential`, use `-UseSsl` (LDAPS). SYSVOL and the share of the audit log are
reached with Kerberos only: a domain read with `-Credential` cannot read the configuration of the
domain, the defaults apply.

## DNS and DHCP { #dns-and-dhcp }

| Tool | What it needs |
|---|---|
| [DNS](../features/dns.md) | nothing more for the zones integrated in Active Directory and their records: they are read and written over LDAP |
| [Moving a zone](../features/dns.md#where-a-zone-is-stored), its conversion, the zones in files | the TCP ports 135 and 49152-65535 of the domain controller (of every one, with Samba) open; on Windows, the module `DnsServer` for a domain controller of Windows; on Linux, `python3-samba` |
| [Replicate Now](../features/sites-and-services.md#replicate-now) | the TCP ports 135 and 49152-65535 of each domain controller open; on Linux, `python3-samba` |
| [DHCP](../features/dhcp.md#the-servers), servers of Windows Server | their RPC reached from the computer (the endpoint mapper, TCP 135, then the port it gives), with an account of *DHCP Administrators* to change them, of *DHCP Users* to read them; on Linux, `python3-samba` and a Kerberos ticket |
| DHCP, Kea | the REST API of its control agent, with the hook `lease_cmds` for the leases; the server declared in the [configuration of the domain](../reference/configuration.md#dhcp) |
| DHCP, ISC dhcpd | its files `dhcpd.conf` and `dhcpd.leases` on a share the consoles read, and OMAPI (TCP 7911) with its key; the server declared in the configuration of the domain |

## Check the installation

```powershell
Import-Module HMAD
Get-Command -Module HMAD -Name *-OADUC*      # the commands of the directory
Get-OADUCDirectory -Server dc.hardenbox.labo | Select-Object DomainName, ServerType, Account, Source
```

On Linux, without the OpenLDAP library, `Get-OADUCDirectory` says what to install; without the
SASL GSSAPI module or a ticket, the error of the connection says it too.

## Updates { #updates }

The updates are read from the [releases of HMAD on GitHub](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/releases). The import of the module
says its version and, when a newer one is published, the command that updates HMAD;
`PSGPOTOOLS_SKIP_UPDATE_CHECK=1` skips this check. The status bar of the consoles of the directory says
it too, in the window of `Start-HMAD` or alone; `OADUC_SKIP_UPDATE_CHECK=1` skips that one.

`Test-OADUCUpdate` gives the details. It compares the version loaded with the latest release as
semantic versions: `1.0.0-preview1` comes before `1.0.0`. The prereleases count when the version
loaded is one (or with `-Prerelease`).

```powershell
Test-OADUCUpdate                          # the version installed, the latest one, the command, the add-ons
Test-OADUCUpdate -Repository Internal     # in a repository of PSResourceGet your company runs
```

The page [Installation](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/installation/#updates) of the main site says how to
update HMAD; [add-ons](../technical/add-ons.md) how they are updated with it. The changes of each
version are in the [changelog](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/changelog/).

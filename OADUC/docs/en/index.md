# HMAD - Directory

This site documents the directory part of **HMAD** (Harden Box for Samba AD - Management Tools): the
users, groups and computers of a domain, its passwords, its delegation, its DNS, DHCP and sites, in
the spirit of the consoles of Windows, in PowerShell 7 with an [Avalonia](https://avaloniaui.net/)
interface. It runs on **Windows and Linux**, and works with **Samba AD** and **Windows Active
Directory** domains alike.

!!! info "One module"
    HMAD is one PowerShell module: the directory (the commands `*-OADUC*`, this site) and the Group
    Policy (the commands `*-PSGPO*`). Its [main site](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/) has the installation, the window of
    `Start-HMAD` and the Group Policy.

![The window of HMAD, on the users and computers](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/assets/screenshots/hmad-users.png)

## Where it comes from

The directory part of HMAD is [OADUC](https://github.com/JM2K69/OADUC) 0.1.0 (Open Active Directory
Users and Computers), by JM2K69, imported with its history. OADUC is itself derived from
[HGPM](https://github.com/JM2K69/PSGPOTools) (PSGPOTools), by the same author, which is the Group
Policy part of HMAD: its foundation was copied from HGPM, renamed, and changed for the objects of the
directory. The file `NOTICE` of the module says what. All are under the Apache License 2.0.

The commands keep the prefix `OADUC`, and so do the names a domain already has: the source `OADUC` of the
event log, the files of the audit log. HMAD reads the configuration of a domain managed with OADUC, in the
folder `OADUC` of SYSVOL, until `Move-HMADConfiguration` moves it to the folder `HMAD`
([update](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/getting-started/installation/#update-from-older)). The directory and the Group Policy each write an audit log,
which can be on the same share ([beside the audit log of the Group
Policy](features/audit-log.md#beside-hgpm)).

## What it brings

<div class="grid cards" markdown>

- **Users and Computers**

    The console of the domain, as Active Directory Users and Computers: the tree, the objects, the
    search, the properties; New, the accounts and their passwords (generated as long as their PSO
    asks), Move, Delete, Rename, the members of the groups, in the menus of a right-click.
    [Users and Computers](features/users-and-computers.md)

- **Password Settings**

    The fine-grained password policies (PSO) of the domain, as the Active Directory Administrative
    Center manages them: created, changed, applied and deleted, and the one a user or a group gets,
    and why, on Windows and Samba AD alike.
    [Password Settings](features/password-settings.md)

- **Delegation**

    The permissions of an object, the delegation of control, the roles of the domain, and who holds
    what on its containers and DNS zones.
    [Delegation](features/delegation.md)

- **DNS and DHCP**

    The DNS zones of the domain and their records, over LDAP; the DHCP servers of Windows, Kea and
    ISC dhcpd.
    [DNS](features/dns.md), [DHCP](features/dhcp.md)

- **Sites and services, AD Editor**

    The topology of the replication of the forest, and every entry of the directory with its
    attributes.
    [Sites and services](features/sites-and-services.md), [AD Editor](features/directory-editor.md)

- **One window**

    `Start-HMAD`: every console is a tool of the same window, in the language and the theme chosen
    for all of them.
    [The window of Start-HMAD](features/start-hmad.md)

- **Audit log**

    What the consoles and the commands changed in the domain, on by default: who, when, from
    where, on which object. Central on a share, a folder per tier, each line chained to the
    previous one and checked when read; filtered and exported to CSV.
    [Audit log](features/audit-log.md)

- **The directory of a domain**

    `Get-OADUCDirectory` reads the domain, its organizational units and containers as Active
    Directory Users and Computers shows them, with the rights of the account, over LDAP, from
    Windows and Linux.
    [First steps](getting-started/first-steps.md#read-the-domain)

- **The configuration of the domain**

    One configuration for every console of the domain, in its SYSVOL
    (`SYSVOL\<domain>\HMAD\Directory.psd1`): only its administrators write it, and it is
    read as data, never run; changed in a window, the groups of Tier 1 that see only what they
    manage among its settings.
    [Configuration](reference/configuration.md#configuration-window)

- **Logs**

    The technical log of each computer, to find the cause of an error, and the log of the system
    (the event log of Windows, syslog/journald), for a SIEM.
    [The log of the system](features/audit-log.md#system-log)

- **Add-ons and updates**

    Modules beside HMAD that add to it (tag `HMADAddOn`, contract 1: the logo of the windows, a
    check before each change, what they know of a change in the audit log), and the newer
    releases of HMAD on GitHub said at import.
    [Add-ons](technical/add-ons.md)

</div>

## At a glance

| | |
|---|---|
| **Runs on** | Windows 10/11 and Server, Linux (Debian, Ubuntu, RHEL...), with PowerShell 7.4 or later |
| **Domains** | Samba AD and Active Directory (Windows Server domain controllers) |
| **Directory** | LDAP (System.DirectoryServices.Protocols), Kerberos; LDAPS with a password |
| **SYSVOL** | The UNC path on Windows; `smbclient` on Linux |
| **Audit log on a share** | The UNC path on Windows; `smbclient` and the Samba Python bindings on Linux |
| **Interface** | Avalonia 11, installed on the first opening of a window; in English and French |

## The lots of OADUC { #lots }

OADUC was built in lots, all in its version 0.1.0, the one HMAD imported:

| Lot | What |
|---|---|
| 0 | The foundation: the platform, LDAP, SYSVOL, the configuration of the domain, the logs, the languages, the audit log, the add-ons, the updates, the launcher |
| 1 | The console of the users and computers, as Active Directory Users and Computers (dsa.msc): the tree of the organizational units and containers, the objects, the search, their properties and actions |
| 2 | LAPS: the passwords of Windows LAPS (encrypted ones too) and of legacy LAPS, in the properties of a computer |
| 3 | The delegation by roles (RBAC): the Security page and its editor, the delegation of control, what an account manages, the roles of the domain and the console Delegation and Roles |
| 4 | DNS, over LDAP: the DNS Manager, its zones and records read and written, their permissions, the delegation of the DNS |
| 5 | DHCP: the DHCP console, the scopes, leases, reservations and options of Windows Server (MS-DHCPM), Kea (REST) and ISC dhcpd (OMAPI), the authorization of the servers |
| 6 | Sites and Services, as dssite.msc: the sites, subnets, site links and their schedules, bridges, servers and connections; the Directory Editor, the equivalent of ADSI Edit: every naming context, its entries and their attributes |

Each console is a tool of the window of `Start-HMAD`, and a command.

## Where to start

1. [Install the module](getting-started/installation.md) and what it needs on your platform.
2. [Open the window](getting-started/first-steps.md) and read your domain.
3. Put the [audit log](features/audit-log.md) on a share, for every console of the domain.

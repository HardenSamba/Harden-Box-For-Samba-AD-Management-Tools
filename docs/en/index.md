# HMAD

**HMAD** (Harden Box for Samba AD - Management Tools) manages a domain, **Samba AD** or **Windows
Active Directory**, from **Windows and Linux**: its Group Policy, as GPMC, and its directory (users,
groups, computers, password policies, delegation, DNS, DHCP, sites). It is one PowerShell 7 module,
with one console, `Start-HMAD`, made with [Avalonia](https://avaloniaui.net/), and a command for
everything the console does.

This documentation is the one of the module and of the Group Policy. The tools of the directory have
theirs beside it: [the directory](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/).

!!! info "Where HMAD comes from"
    HMAD is a fork of [HGPM](https://github.com/JM2K69/PSGPOTools) (PSGPOTools), a product of the
    [Hardenad](https://hardenad.net/) community, into which [OADUC](https://github.com/JM2K69/OADUC)
    was imported; both are by JM2K69. It replaces the two modules: see
    [coming from HGPM or OADUC](getting-started/installation.md#coming-from-hgpm-or-oaduc).

![The window of HMAD](assets/screenshots/hmad-window.png)

The Group Policy Management page, on the two domains of the [lab](getting-started/lab.md):

=== "Samba AD (Linux)"

    ![The Group Policy Management view on a Samba AD domain](assets/screenshots/01-console-domain.png)

=== "Active Directory (Windows)"

    ![The Group Policy Management view on an Active Directory domain](assets/screenshots/65-console-active-directory.png)

## What it does

<div class="grid cards" markdown>

- **One window**

    `Start-HMAD`: every tool of the module in one window, in the same language, the same theme and on
    the same domain.
    [The HMAD window](features/start-hmad.md)

- **The directory**

    The users, groups, computers and organizational units, LAPS, the delegation by roles, the DNS, the
    DHCP, the sites, and every attribute of the directory.
    [The directory](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/)

- **Commands named as those of Microsoft**

    The names of the modules GroupPolicy (`Get-GPO`, `Set-GPRegistryValue`...) and ActiveDirectory
    (`Get-ADUser`, `New-ADUser`...), for Samba AD and Active Directory, from Windows and Linux.
    [GroupPolicy](compatibility-grouppolicy.md), [ActiveDirectory](compatibility-activedirectory.md)

- **Group Policy Management view**

    The domain, its OUs and their GPO links, the Group Policy Objects, as GPMC shows them; create,
    link, delete and restore GPOs, enforce, disable and order their links, block the inheritance, set their status and security filtering.
    [The console](features/console.md)

- **Policy editor**

    The administrative templates (ADMX/ADML), the security settings (GptTmpl.inf) and the Group
    Policy Preferences of a GPO, read from SYSVOL and saved there.
    [The policy editor](features/policy-editor.md)

- **History and approval**

    Backups with comments and labels, a timeline of each GPO, the differences between two
    versions, restore, drift from the approved version, and an approval workflow Tier 0 / Tier 1.
    [Backups and history](features/backup-history.md)

- **Rights of the domain**

    The console offers what the account manages (its delegations) and shows the rest read only, the configuration is the one of
    the domain (SYSVOL), and the workflow relies on the ACLs of the directory and of SYSVOL only.
    [Delegation](features/delegation.md)

- **Password policies (PSO)**

    The fine-grained password policies, as the Active Directory Administrative Center: create and
    apply them, and see which one applies to a user or a group, and why.
    [Password policies](features/password-policies.md)

- **WMI Filter Creator**

    WMI filters built from ready-made queries or a query builder, checked as they are typed,
    tested on the computer, exported to `.mof` or created in the domain.
    [WMI filter creator](features/wmi-filter-creator.md)

- **Policy Analyzer**

    GPOs, backups and the security baselines of Microsoft compared setting by setting, with the
    `.PolicyRules` files of the Security Compliance Toolkit; a baseline written in a GPO.
    [Policy Analyzer](features/policy-analyzer.md)

- **Audit log**

    What the consoles and the commands changed in the domain, on by default: who, when, from
    where, on which GPO, filtered and exported to CSV.
    [Audit log](features/audit-log.md)

</div>

## At a glance

| | |
|---|---|
| **Runs on** | Windows 10/11 and Server, Linux (Debian, Ubuntu, RHEL...), with PowerShell 7.4 or later |
| **Domains** | Samba AD (4.x) and Active Directory (Windows Server domain controllers) |
| **Directory** | LDAP (System.DirectoryServices.Protocols), Kerberos; LDAPS with a password |
| **SYSVOL** | The UNC path on Windows; `smbclient` and the Samba Python bindings on Linux |
| **GPO creation and deletion** | RSAT (`New-GPO`, `Remove-GPO`) on Windows; `samba-tool` on Linux |
| **Interface** | Avalonia 11, installed on the first opening of the window |

## Where to start

1. [Install the module](getting-started/installation.md) and what it needs on your platform.
2. [Start HMAD](getting-started/first-steps.md) on your domain.
3. Follow a [workflow](workflows/index.md): create and link a GPO, back it up and restore it,
   approve the GPOs of the Tier 1 technicians.

The screenshots of this documentation come from the [lab](getting-started/lab.md): a Samba AD
domain `hardenbox.labo` and a Windows domain `powershell.labo`.

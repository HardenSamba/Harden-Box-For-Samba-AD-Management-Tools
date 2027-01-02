# The HMAD window

`Start-HMAD` opens HMAD: one window with every tool of the module, those of the Group Policy and
those of the directory. The navigation bar on the left shows a tool, the header has the domain, the
language and the theme for all of them, and the status bar at the bottom is the one of the tool
shown.

```powershell
Import-Module HMAD
Start-HMAD
Start-HMAD -View Users                          # on the users and computers
Start-HMAD -Server dc.hardenbox.labo -Language fr-FR
```

![The window of HMAD, on the Group Policy](../assets/screenshots/hmad-window.png)

## The tools

| Key | Tool | `-View` | What it does |
|---|---|---|---|
| Ctrl+1 | Group Policy | `Gpo` | three pages, shown by the buttons above the tool: [Group Policy Management](console.md), the GPOs of the domain, their links, settings, delegation and backups, as GPMC; [WMI Filter Creator](wmi-filter-creator.md); [Policy Analyzer](policy-analyzer.md) |
| Ctrl+2 | [Users and computers][users] | `Users` | the users, groups, computers and organizational units, their properties, LAPS |
| Ctrl+3 | [Passwords][passwords] | `Passwords` | the fine-grained password policies (PSO), and the one a user or a group gets |
| Ctrl+4 | [Delegation][delegation] | `Delegation` | the roles of the domain, and what each organizational unit delegates to whom |
| Ctrl+5 | [DNS][dns] | `Dns` | the DNS zones of the domain and their records |
| Ctrl+6 | [DHCP][dhcp] | `Dhcp` | the DHCP servers, their scopes, reservations, options and leases |
| Ctrl+7 | [Sites and services][sites] | `Sites` | the sites of the forest, their subnets, their links and the replication between them |
| Ctrl+8 | [AD Editor][editor] | `Editor` | every object and attribute of the directory, as ADSI Edit shows them |
| Ctrl+9 | Audit Log | `Audit` | two pages: what was changed in the [directory][directory-audit], and in the [Group Policy](audit-log.md) |
| Ctrl+0 | [Configuration][directory-configuration] | `Configuration` | the settings of the directory tools for the domain; those of the Group Policy are in **Settings**, in Group Policy Management ([central configuration](configuration.md)) |

![The window of HMAD, on the users and computers](../assets/screenshots/hmad-users.png)

- **A tool opens the first time it is chosen**, and says meanwhile that it reads the domain. It then
  stays as it was left when another one is shown: the selection, a search, what is typed and not
  saved.
- **A tool that cannot open** says why in its page, with **Retry** and the line that [chooses another
  domain](#change-the-domain); the others go on.
- F5 reads the domain again in **Group Policy Management** and in the tools of the directory, except
  **Audit log** and **Configuration**; Ctrl+F searches in **Group Policy Management** and in **Users
  and computers**.
- Closing the window closes every tool. Changes of the **Configuration** tool not saved keep it open a
  first time and say so; a central store being written keeps it open until the end. What is typed and
  not saved in the other tools is lost.

## The domain

HMAD opens on the domain of the computer. `-DomainName` chooses another one: HMAD finds its domain controllers in the
DNS, and works on its PDC emulator when it answers. `-Server` chooses the domain controller, by its DNS name;
`-Credential` and `-UseSsl`, the account and LDAPS. When the computer is in no domain, the tools show a sample
directory, whose changes stay in memory.

### Change the domain or the domain controller { #change-the-domain }

The line at the top of each tool says which domain and which domain controller it works on. **Change...** opens it:

![The bar of the connection, open](../assets/screenshots/83-change-dc.png)

- **Domain**: the DNS name of a domain, the same or another one.
- **Domain controller**: *PDC emulator (automatic)*, or one of the domain controllers found for the domain typed.
  *Another one, by its name* takes the name of one that is not in the list.
- **Connect**, or Enter, reads the domain and shows it in the tool, which stays open. **Cancel**, or Escape, closes the
  bar.

What to know:

- **Each tool has its own connection.** Two tools can work on two domains: each one writes in its own, with the
  configuration and the audit log of this domain. The header and the title of the window say where the tool shown works.
  A tool opened for the first time starts on the connection of the tool shown before it.
- **The tool keeps its domain when the other one cannot be read**, and the bar says why.
- **The change is refused while something is in progress**: a window opened from the tool, an operation that runs, a GPO
  being edited. Changes of **Configuration** not saved refuse it a first time; **Connect** again drops them.
- **The account stays the same**: the one of the session, or the one of `-Credential`, which the bar names.
- F5 reads the domain again from the same domain controller.
- The tools in a window of their own have the same bar. The DHCP servers given by `-DhcpServer` and an audit log opened
  from a folder (`-Path`) belong to no domain: no bar there. `Show-PSOManagerAvalonia` has none either.

When the domain has no central store and your account administers it, the Group Policy tool offers to
create it: see [the central store](../getting-started/installation.md#central-store-proposed).

When a setting of the DNS partitions is missing (`msDS-SDReferenceDomain`, which Samba leaves out when
it makes a domain) and your account may write it, a banner recommends the command
`Repair-OADUCDnsPartition`: without the setting, a domain controller of Windows refuses new DNS names.
The banner is about the domain of the tool shown. The command is optional, and HMAD writes nothing by itself. **Copy the command** takes it to run in another
PowerShell window, **Later** closes the banner until the next start, and **Do not recommend again** closes
it for good for this domain.

## The forms

The fields of the forms can be those of the domain: other labels, required, read only or hidden fields,
attributes added, lists and values calculated by a PowerShell command. One file of SYSVOL says it for every
HMAD: see [Forms of the domain](forms.md). `-FormPath` tries a file of this computer first, and
`-FormCommand` says whether the commands of the forms run.

## Language and theme

- **The list of languages** (English, Français) changes the language of every tool. The window is
  made again on the tool shown and the domain it works on, and the other tools start from there again: HMAD
  asks first, since what is typed and not saved is lost. **At the next start** keeps the window as it is and only saves the
  choice. It is kept in the settings of the user, `Start-HMAD` starts on it the next time;
  `-Language` chooses another one.
- **Dark mode / Light mode** changes the theme of every tool and of the windows they open. The choice
  is kept in the settings of the user too, and the windows of HMAD open in other PowerShell sessions
  follow it within a second.

![The HMAD window in dark mode](../assets/screenshots/hmad-window-dark.png)

## A tool in a window of its own

Each tool still has its command, which opens it alone, in a window of its own, with parameters
`Start-HMAD` does not have (a folder of ADMX files, a file to open...):

| Command | Tool |
|---|---|
| `Show-GPOManagerAvalonia` | [Group Policy Management](console.md) |
| `Show-WmiFilterCreatorAvalonia` | [WMI Filter Creator](wmi-filter-creator.md) |
| `Show-PolicyAnalyzerAvalonia` | [Policy Analyzer](policy-analyzer.md) |
| `Show-PSOManagerAvalonia` | [the password policies](password-policies.md), the console that came from HGPM |
| `Show-AuditLogAvalonia` | [the audit log of the Group Policy](audit-log.md) |
| `Show-OADUCUsersAndComputers`, `Show-OADUCPasswordSettings`, `Show-OADUCDelegation`, `Show-OADUCDnsManager`, `Show-OADUCDhcpManager`, `Show-OADUCSitesAndServices`, `Show-OADUCDirectoryEditor`, `Show-OADUCAuditLog`, `Show-OADUCConfiguration` | the [tools of the directory][directory] |

Such a command, like `Start-HMAD`, gives the prompt back once its window is closed. A PowerShell
session has one window of `Start-HMAD`; another session can open another one.

## Start-HGPM and Start-OADUC

The two launchers with tiles of HGPM and OADUC are gone: `Start-HGPM` and `Start-OADUC` are aliases
of `Start-HMAD`, with the same parameters. `Start-HGPM` opens the window on the Group Policy,
`Start-OADUC` on the users and computers.

## About { #about }

**About**, at the right of the header, says which HMAD this is: the version of the module and the
folder it runs from, the add-ons that are not loaded and why, the version of PowerShell and the
system. It links to the source code of HMAD, to the two projects it is made from,
[HGPM](https://github.com/JM2K69/PSGPOTools) and [OADUC](https://github.com/JM2K69/OADUC), and to
[hardenad.net](https://hardenad.net/). The links open in the browser of the system; **Close**, or
Escape, goes back to the tool.

[users]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/users-and-computers/
[passwords]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/password-settings/
[delegation]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/delegation/
[dns]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/dns/
[dhcp]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/dhcp/
[sites]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/sites-and-services/
[editor]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/directory-editor/
[directory-audit]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/features/audit-log/
[directory-configuration]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/reference/configuration/
[directory]: https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/

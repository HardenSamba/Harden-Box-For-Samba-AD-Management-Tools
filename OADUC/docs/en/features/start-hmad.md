# The window of Start-HMAD

`Start-HMAD` opens the window of HMAD: its tools in a navigation bar on the left, the language and
the theme in the header, for every tool. The consoles of the directory are tools of this window, next
to the Group Policy. A tool stays as it was left when another one is shown.

```powershell
Import-Module HMAD
Start-HMAD -View Users                             # the window, on the users and computers
Start-HMAD -View Dns -Server dc.hardenbox.labo     # Linux: a Kerberos ticket first (kinit)
```

`Start-OADUC` is an alias of `Start-HMAD`: called by this name, it opens the window on the users and
computers.

![The window of HMAD, on the users and computers](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/assets/screenshots/hmad-users.png)

The page [The window of HMAD](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/features/start-hmad/) of the main site describes the window: its
tools, its keyboard shortcuts, its language, its theme and **About**.

## The tools of the directory

| Tool | `-View` | Alone in a window of its own | What it does |
|---|---|---|---|
| [Users and computers](users-and-computers.md) | `Users` | `Show-OADUCUsersAndComputers` | The users, groups, computers and organizational units of the domain, as Active Directory Users and Computers (dsa.msc); LAPS is in the properties of a computer |
| [Passwords](password-settings.md) | `Passwords` | `Show-OADUCPasswordSettings` | The fine-grained password policies (PSO) of the domain and the ones a user or a group gets, as the Active Directory Administrative Center |
| [Delegation](delegation.md) | `Delegation` | `Show-OADUCDelegation` | The roles of the domain, who holds them and where, the tasks delegated and their drift |
| [DNS](dns.md) | `Dns` | `Show-OADUCDnsManager` | The DNS zones of the domain integrated in Active Directory and their records, as the DNS Manager |
| [DHCP](dhcp.md) | `Dhcp` | `Show-OADUCDhcpManager` | The DHCP servers of Windows, Kea and ISC dhcpd: their scopes, leases, reservations and options, as the DHCP console |
| [Sites and services](sites-and-services.md) | `Sites` | `Show-OADUCSitesAndServices` | The sites of the forest, their subnets, the site links and the replication of the domain controllers, as Active Directory Sites and Services |
| [AD Editor](directory-editor.md) | `Editor` | `Show-OADUCDirectoryEditor` | Every entry of the forest and its attributes, in every naming context, as ADSI Edit |
| [Audit Log](audit-log.md), page **Directory** | `Audit` | `Show-OADUCAuditLog` | What the consoles and the commands changed in the directory: who, when, from where, on which object. The page **Group Policy** shows the changes of the GPOs |
| [Configuration](../reference/configuration.md#configuration-window) | `Configuration` | `Show-OADUCConfiguration` | The settings of the directory for the domain: the audit log, the passwords, what the accounts that manage a part of it see |

`-DomainName`, `-Server`, `-Credential` and `-UseSsl` of `Start-HMAD` go to every tool. The other parameters of a
console (`-Path`, `-Identity`...) are those of its command, which opens it in a window of its own.
Then **Change...**, at the top of each tool, chooses
[another domain or another domain controller](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/features/start-hmad/#change-the-domain) for this tool,
in the window of HMAD as in its own.
When a tool cannot open, its page says why, with **Retry**; the window writes the details to the
[technical log of the Group Policy part](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/en/features/audit-log/#the-technical-log).

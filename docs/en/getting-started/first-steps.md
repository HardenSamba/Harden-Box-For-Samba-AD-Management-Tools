# First steps

## Open HMAD

```powershell
# Linux: a Kerberos ticket first
kinit administrator@HARDENBOX.LABO

Import-Module HMAD
Start-HMAD
```

[The window of HMAD](../features/start-hmad.md) has every tool of the module, in the navigation bar on
the left: the Group Policy, the users and computers, the passwords, the delegation, the DNS, the DHCP,
the sites, the AD editor, the audit log and the configuration. A tool opens on the domain of the
computer the first time it is chosen, and stays as you left it when you go to another one. The language
and the theme, in the header, are those of every tool.

![The window of HMAD](../assets/screenshots/hmad-window.png)

This page goes on with the Group Policy; the tools of the directory have
[their own first steps](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/getting-started/first-steps/).

## Choose the domain

Without parameters, HMAD finds the domain itself: the domain of the computer (Windows,
or `smb.conf` / `krb5.conf` on Linux), or the computer itself when it is a domain controller.
Give the domain controller when it cannot:

```powershell
Start-HMAD -Server dc.hardenbox.labo
```

For a domain the computer is not in, its name is enough when the DNS servers of the computer know it:

```powershell
Start-HMAD -DomainName corp.contoso.com -Credential (Get-Credential) -UseSsl
```

HMAD finds its domain controllers in the DNS (the records `_ldap._tcp.dc._msdcs`) and reads it from the
PDC emulator, or from another one when it does not answer. Every command of a tool and `Get-PSGPODirectory` take `-DomainName` too.

Once HMAD is open, **Change...** at the top of each tool chooses [another domain or another domain
controller](../features/start-hmad.md#change-the-domain).

When the domain cannot be read (no ticket, server unreachable...), the window still opens and
says why; **Change...** connects it elsewhere. When no domain is found at all, it shows a sample directory under a
**demonstration environment** banner, to discover the console offline.

Each tool is also a command, which opens it in a window of its own and takes the parameters
`Start-HMAD` does not have. For the Group Policy:

```powershell
Show-GPOManagerAvalonia -Server dc.hardenbox.labo
```

## The administrative templates

The policy editor needs the ADMX and ADML files. When the domain has no central store and your account
administers it, a window [proposes to create it](installation.md#central-store-proposed), with the files
of Windows and of the products you choose. Otherwise, the first time, a window asks for the
`PolicyDefinitions` folder (the local one on Windows, a copy or the central store of SYSVOL on Linux) and the language of its ADML files, detected from the
names of its language folders; the choice is remembered, and asked for again after a load that
failed. After that, the console opens at once and reads them the first time it needs them (the
editor, the **Settings** and **History** tabs, a report), under a banner: a few seconds once, then
about a second from [the cache](installation.md#admx-cache) of the files read before. A template without an ADML in the language
takes the one of en-US, as the Group Policy editor, and a file that cannot be read is left out:
the banner names it.

![The console reading the administrative templates the first time it needs them](../assets/screenshots/82-admx-loading.png)

You can also load them beforehand:

```powershell
Initialize-PSGPOAdmx -Path \\hardenbox.labo\SYSVOL\hardenbox.labo\Policies\PolicyDefinitions -UICulture en-US
Show-GPOManagerAvalonia
```

On Linux, the central store is read through the SYSVOL share mounted
(`/mnt/sysvol/hardenbox.labo/Policies/PolicyDefinitions`), which the console finds by itself: see
[the central store on Linux](installation.md#central-store-linux). Whenever the central store of the
domain is there, the console reads it, as GPMC: **Administrative Templates** in the tree is blue
then, and its tooltip gives the folder the ADMX files come from.

## Find your way in the window

![The details of a GPO](../assets/screenshots/02-gpo-details.png)

- **Left**: the domain, its OUs with their GPO links (by link order), **Group Policy Objects**,
  and **Deleted GPOs** (the recycle bin, from the backups).
- **Right**: the details of what is selected, and for a GPO its **Settings** and **History** tabs.
- **Right click**: what you can do there, as GPMC (create and link, link an existing GPO, edit,
  delete a link, delete, restore, approve...). Only what your account may do is offered.
- **Top**: Refresh, the ADMX browser, the **Settings** window (configuration of the domain).
- **Bottom**: this computer, its domain, and the domain controller with its directory service.

## The password policies

**Passwords**, in the navigation bar, manages the fine-grained password policies (PSO) of the domain,
as the Active Directory Administrative Center: create and apply them, and see which one a user or a
group gets, and why.

See [password policies](../features/password-policies.md).

## From the command line

Everything the window does is also a command, for scripts and scheduled tasks:

```powershell
$Directory = Get-PSGPODirectory -Server dc.hardenbox.labo
Backup-PSGPO -Directory $Directory -Path /srv/gpo-backups
Get-PSGPODrift -Directory $Directory -Path /srv/gpo-backups | Where-Object State -EQ Drifted
```

See [the commands](../reference/commands.md).
